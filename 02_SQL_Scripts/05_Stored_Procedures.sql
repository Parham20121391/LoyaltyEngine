USE LoyaltyEngineDB;
GO

-- ==========================================================
-- 1. رویه ثبت‌نام عضو جدید و واریز پاداش معرف
-- ==========================================================
CREATE PROCEDURE dbo.sp_RegisterMemberWithReferral
    @FullName NVARCHAR(100),
    @MobileNumber CHAR(11),
    @BirthDate DATE = NULL,
    @City NVARCHAR(50),
    @District NVARCHAR(50) = NULL,
    @ReferrerMobile CHAR(11) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ReferrerID INT = NULL;
    DECLARE @ReferrerName NVARCHAR(100) = NULL;
    DECLARE @NewMemberID INT;
    DECLARE @ReferralBonusPoints INT = 100; -- امتیاز هدیه معرفی دوست

    -- پاکسازی فاصله‌های اضافی شماره معرف (اگر خالی بود NULL شود)
    SET @ReferrerMobile = NULLIF(LTRIM(RTRIM(@ReferrerMobile)), '');

    BEGIN TRY
        BEGIN TRANSACTION;

        -- بررسی ۱: شماره موبایل تکراری نباشد
        IF EXISTS (SELECT 1 FROM Members WHERE MobileNumber = @MobileNumber)
            THROW 50010, N'خطا: این شماره موبایل قبلاً در باشگاه مشتریان ثبت شده است.', 1;

        -- بررسی ۲: اگر شماره معرف وارد شده، اعتبارسنجی شود
        IF @ReferrerMobile IS NOT NULL
        BEGIN
            -- جلوگیری از خودمعرفی (Self-Referral)
            IF @ReferrerMobile = @MobileNumber
                THROW 50011, N'خطا: کاربر نمی‌تواند شماره موبایل خودش را به‌عنوان معرف ثبت کند!', 1;

            -- یافتن معرف و اطمینان از فعال بودن او
            SELECT @ReferrerID = MemberID, @ReferrerName = FullName
            FROM Members
            WHERE MobileNumber = @ReferrerMobile AND IsActive = 1;

            IF @ReferrerID IS NULL
                THROW 50012, N'خطا: شماره موبایل معرف یافت نشد یا حساب او غیرفعال است.', 1;
        END

        -- درج عضو جدید در سطح پایه (برنزی = 1)
        INSERT INTO Members (FullName, MobileNumber, BirthDate, City, District, CurrentTierID, ReferrerMemberID)
        VALUES (@FullName, @MobileNumber, @BirthDate, @City, @District, 1, @ReferrerID);

        -- گرفتن شناسه عضوی که همین الان ساخته شد
        SET @NewMemberID = SCOPE_IDENTITY();

        -- ثبت پیامک خوش‌آمدگویی برای عضو جدید
        INSERT INTO SMSOutboxQueue (MemberID, MobileNumber, MessageType, MessageBody, SendStatus)
        VALUES (
            @NewMemberID,
            @MobileNumber,
            'Welcome',
            @FullName + N' عزیز، به باشگاه مشتریان ما خوش آمدید!',
            'Pending'
        );

        -- اگر معرف معتبر داشت: واریز امتیاز هدیه (با انقضای ۶ ماهه) + پیامک پاداش
        IF @ReferrerID IS NOT NULL
        BEGIN
            INSERT INTO PointLedger (MemberID, PurchaseID, EventType, PointsDelta, RemainingPoints, ExpiresAt)
            VALUES (
                @ReferrerID,
                NULL,
                'EarnReferral',
                @ReferralBonusPoints,
                @ReferralBonusPoints,
                CAST(DATEADD(MONTH, 6, GETDATE()) AS DATE)
            );

            UPDATE Members
            SET TotalLifetimePoints = TotalLifetimePoints + @ReferralBonusPoints,
                AvailablePoints = AvailablePoints + @ReferralBonusPoints
            WHERE MemberID = @ReferrerID;

            INSERT INTO SMSOutboxQueue (MemberID, MobileNumber, MessageType, MessageBody, SendStatus)
            VALUES (
                @ReferrerID,
                @ReferrerMobile,
                'ReferralBonus',
                @ReferrerName + N' عزیز، بابت معرفی ' + @FullName + N' تعداد ۱۰۰ امتیاز هدیه دریافت کردید!',
                'Pending'
            );
        END

        COMMIT TRANSACTION;

        -- نمایش خلاصه نتیجه ثبت‌نام
        SELECT @NewMemberID AS NewMemberID, @FullName AS FullName, @MobileNumber AS MobileNumber, @ReferrerID AS ReferrerID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

-- ==========================================================
-- 2. رویه ثبت خرید، اعمال ایمن کوپن و اعطای امتیاز
-- ==========================================================
CREATE PROCEDURE dbo.sp_RecordPurchaseAndAwardPoints
    @MobileNumber CHAR(11),
    @BranchID INT,
    @GrossAmount DECIMAL(18, 0),
    @CouponCode VARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @MemberID INT;
    DECLARE @CurrentTierID TINYINT;
    DECLARE @CouponID INT = NULL;
    DECLARE @DiscountType VARCHAR(10);
    DECLARE @DiscountValue DECIMAL(18, 0);
    DECLARE @DiscountAmount DECIMAL(18, 0) = 0;
    DECLARE @NetAmount DECIMAL(18, 0);
    DECLARE @EarnedPoints INT = 0;
    DECLARE @NewPurchaseID BIGINT;

    SET @CouponCode = NULLIF(LTRIM(RTRIM(@CouponCode)), '');

    BEGIN TRY
        BEGIN TRANSACTION;

        -- بررسی ۱: مبلغ فاکتور باید بزرگ‌تر از صفر باشد
        IF @GrossAmount <= 0
            THROW 50020, N'خطا: مبلغ فاکتور باید بیشتر از صفر باشد.', 1;

        -- بررسی ۲: عضو وجود داشته و فعال باشد
        SELECT @MemberID = MemberID, @CurrentTierID = CurrentTierID
        FROM Members
        WHERE MobileNumber = @MobileNumber AND IsActive = 1;

        IF @MemberID IS NULL
            THROW 50021, N'خطا: عضوی با این شماره موبایل یافت نشد یا غیرفعال است.', 1;

        -- بررسی ۳: شعبه معتبر و فعال باشد
        IF NOT EXISTS (SELECT 1 FROM Branches WHERE BranchID = @BranchID AND IsActive = 1)
            THROW 50022, N'خطا: شعبه انتخاب‌شده معتبر نیست.', 1;

        -- بررسی ۴: اگر کد تخفیف ارسال شده، اعتبارسنجی کامل انجام شود
        IF @CouponCode IS NOT NULL
        BEGIN
            DECLARE @CouponOwnerID INT;
            DECLARE @IsRedeemed BIT;
            DECLARE @CouponExpiresAt DATETIME2;

            SELECT
                @CouponID = c.CouponID,
                @CouponOwnerID = c.MemberID,
                @IsRedeemed = c.IsRedeemed,
                @CouponExpiresAt = c.ExpiresAt,
                @DiscountType = r.DiscountType,
                @DiscountValue = r.DiscountValue
            FROM Coupons AS c
            INNER JOIN RewardCatalog AS r ON c.RewardID = r.RewardID
            WHERE c.CouponCode = @CouponCode;

            IF @CouponID IS NULL
                THROW 50023, N'خطا: کد تخفیف وارد شده وجود ندارد.', 1;

            IF @CouponOwnerID <> @MemberID
                THROW 50024, N'خطا: این کد تخفیف متعلق به این عضو نیست!', 1;

            IF @IsRedeemed = 1
                THROW 50025, N'خطا: این کد تخفیف قبلاً استفاده شده است!', 1;

            IF @CouponExpiresAt <= SYSDATETIME()
                THROW 50026, N'خطا: تاریخ اعتبار این کد تخفیف منقضی شده است!', 1;

            -- محاسبه مبلغ تخفیف (ثابت یا درصدی)
            IF @DiscountType = 'Fixed'
                SET @DiscountAmount = @DiscountValue;
            ELSE IF @DiscountType = 'Percent'
                SET @DiscountAmount = CAST(FLOOR(@GrossAmount * (@DiscountValue / 100.0)) AS DECIMAL(18, 0));

            -- جلوگیری از بیشتر شدن تخفیف نسبت به کل فاکتور
            IF @DiscountAmount > @GrossAmount
                SET @DiscountAmount = @GrossAmount;

            -- علامت‌گذاری کوپن به‌عنوان مصرف‌شده
            UPDATE Coupons
            SET IsRedeemed = 1,
                RedeemedAt = SYSDATETIME()
            WHERE CouponID = @CouponID;
        END

        -- محاسبه مبلغ خالص و امتیاز خرید (با فراخوانی تابع اسکالر خودمان)
        SET @NetAmount = @GrossAmount - @DiscountAmount;
        SET @EarnedPoints = dbo.fn_CalculatePurchasePoints(@NetAmount, @CurrentTierID);

        -- ثبت فاکتور در جدول Purchases
        INSERT INTO Purchases (MemberID, BranchID, GrossAmount, DiscountAmount, NetAmount, CouponID)
        VALUES (@MemberID, @BranchID, @GrossAmount, @DiscountAmount, @NetAmount, @CouponID);

        SET @NewPurchaseID = SCOPE_IDENTITY();

        -- اگر امتیاز جدید بیشتر از صفر بود: ثبت در دفتر کل و آپدیت عضو
        IF @EarnedPoints > 0
        BEGIN
            INSERT INTO PointLedger (MemberID, PurchaseID, EventType, PointsDelta, RemainingPoints, ExpiresAt)
            VALUES (
                @MemberID,
                @NewPurchaseID,
                'EarnPurchase',
                @EarnedPoints,
                @EarnedPoints,
                CAST(DATEADD(MONTH, 6, GETDATE()) AS DATE)
            );

            -- آپدیت امتیاز عضو (در صورت عبور از حدنصاب، تریگر ارتقای سطح خودکار اجرا می‌شود)
            UPDATE Members
            SET TotalLifetimePoints = TotalLifetimePoints + @EarnedPoints,
                AvailablePoints = AvailablePoints + @EarnedPoints
            WHERE MemberID = @MemberID;
        END

        COMMIT TRANSACTION;

        -- بازگرداندن رسید خرید برای نمایش در میز صندوقدار
        SELECT
            @NewPurchaseID AS PurchaseID,
            @GrossAmount AS GrossAmount,
            @DiscountAmount AS DiscountAmount,
            @NetAmount AS NetAmount,
            @EarnedPoints AS EarnedPoints;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

USE LoyaltyEngineDB;
GO

-- ==========================================================
-- 3. رویه تبدیل امتیاز به کد تخفیف یک‌بارمصرف
-- ==========================================================
CREATE PROCEDURE dbo.sp_RedeemPointsForCoupon
    @MemberID INT,
    @RewardID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @AvailablePoints INT;
    DECLARE @RequiredPoints INT;
    DECLARE @ValidDays INT;
    DECLARE @RewardTitle NVARCHAR(150);
    DECLARE @NewCouponCode VARCHAR(20);
    DECLARE @ExpiresAt DATETIME2;
    DECLARE @NewCouponID INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- بررسی ۱: عضو وجود داشته و فعال باشد
        SELECT @AvailablePoints = AvailablePoints
        FROM Members
        WHERE MemberID = @MemberID AND IsActive = 1;

        IF @AvailablePoints IS NULL
            THROW 50030, N'خطا: عضو مورد نظر یافت نشد یا غیرفعال است.', 1;

        -- بررسی ۲: جایزه وجود داشته و فعال باشد
        SELECT
            @RequiredPoints = RequiredPoints,
            @ValidDays = ValidDays,
            @RewardTitle = RewardTitle
        FROM RewardCatalog
        WHERE RewardID = @RewardID AND IsActive = 1;

        IF @RequiredPoints IS NULL
            THROW 50031, N'خطا: جایزه انتخاب‌شده معتبر یا فعال نیست.', 1;

        -- بررسی ۳: کفایت امتیاز قابل مصرف (جلوگیری از منفی شدن موجودی)
        IF @AvailablePoints < @RequiredPoints
            THROW 50032, N'خطا: امتیاز قابل مصرف شما برای دریافت این جایزه کافی نیست!', 1;

        -- کسر امتیاز از حساب عضو
        UPDATE Members
        SET AvailablePoints = AvailablePoints - @RequiredPoints
        WHERE MemberID = @MemberID;

        -- ثبت رکورد منفی (Redeem) در دفتر کل امتیازها
        INSERT INTO PointLedger (MemberID, PurchaseID, EventType, PointsDelta, RemainingPoints, ExpiresAt)
        VALUES (@MemberID, NULL, 'Redeem', -@RequiredPoints, 0, NULL);

        -- تولید کد تخفیف یکتا و محاسبه تاریخ انقضا
        SET @NewCouponCode = 'CPN-' + CAST(@MemberID AS VARCHAR(5)) + '-' + UPPER(LEFT(REPLACE(CAST(NEWID() AS VARCHAR(36)), '-', ''), 6));
        SET @ExpiresAt = DATEADD(DAY, @ValidDays, SYSDATETIME());

        -- درج کوپن جدید در جدول Coupons
        INSERT INTO Coupons (CouponCode, MemberID, RewardID, IssuedAt, ExpiresAt, IsRedeemed)
        VALUES (@NewCouponCode, @MemberID, @RewardID, SYSDATETIME(), @ExpiresAt, 0);

        SET @NewCouponID = SCOPE_IDENTITY();

        COMMIT TRANSACTION;

        -- نمایش اطلاعات کوپن صادرشده
        SELECT
            @NewCouponID AS CouponID,
            @NewCouponCode AS CouponCode,
            @RewardTitle AS RewardTitle,
            @RequiredPoints AS PointsSpent,
            (@AvailablePoints - @RequiredPoints) AS RemainingAvailablePoints,
            @ExpiresAt AS ExpiresAt;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

-- ==========================================================
-- 4. رویه انقضای گروهی امتیازهای تاریخ‌گذشته
-- ==========================================================
CREATE PROCEDURE dbo.sp_ExpireOutdatedPoints
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ExpiredRows TABLE (
        LedgerID BIGINT,
        MemberID INT,
        ExpiredPoints INT
    );

    BEGIN TRY
        BEGIN TRANSACTION;

        -- ۱. شناسایی تمام ردیف‌های تاریخ‌گذشته با مانده مثبت
        INSERT INTO @ExpiredRows (LedgerID, MemberID, ExpiredPoints)
        SELECT LedgerID, MemberID, RemainingPoints
        FROM PointLedger
        WHERE ExpiresAt < CAST(GETDATE() AS DATE)
          AND RemainingPoints > 0;

        -- اگر هیچ امتیاز منقضی‌شده‌ای وجود نداشت، گزارش صفر برگردان
        IF NOT EXISTS (SELECT 1 FROM @ExpiredRows)
        BEGIN
            COMMIT TRANSACTION;
            SELECT 0 AS ProcessedRowsCount, 0 AS TotalExpiredPoints;
            RETURN;
        END

        -- ۲. درج گروهی رکوردهای منفی (Expire) در PointLedger با INSERT INTO SELECT
        INSERT INTO PointLedger (MemberID, PurchaseID, EventType, PointsDelta, RemainingPoints, ExpiresAt)
        SELECT MemberID, NULL, 'Expire', -ExpiredPoints, 0, NULL
        FROM @ExpiredRows;

        -- ۳. کسر دقیق امتیازهای منقضی‌شده از موجودی اعضا (با کنترل عدم منفی شدن)
        UPDATE m
        SET m.AvailablePoints = CASE
            WHEN m.AvailablePoints >= exp.TotalExpired THEN m.AvailablePoints - exp.TotalExpired
            ELSE 0
        END
        FROM Members AS m
        INNER JOIN (
            SELECT MemberID, SUM(ExpiredPoints) AS TotalExpired
            FROM @ExpiredRows
            GROUP BY MemberID
        ) AS exp ON m.MemberID = exp.MemberID;

        -- ۴. صفر کردن RemainingPoints ردیف‌های پردازش‌شده تا دوباره منقضی نشوند
        UPDATE pl
        SET pl.RemainingPoints = 0
        FROM PointLedger AS pl
        INNER JOIN @ExpiredRows AS er ON pl.LedgerID = er.LedgerID;

        COMMIT TRANSACTION;

        -- نمایش گزارش خلاصه عملیات انقضا
        SELECT
            COUNT(*) AS ProcessedRowsCount,
            SUM(ExpiredPoints) AS TotalExpiredPoints
        FROM @ExpiredRows;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO