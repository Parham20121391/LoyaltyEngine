USE LoyaltyEngineDB;
GO

-- ==========================================================
-- 1. Translate Existing Seed Data to English
-- ==========================================================
UPDATE LoyaltyTiers SET TierName = CASE TierID
    WHEN 1 THEN 'Bronze'
    WHEN 2 THEN 'Silver'
    WHEN 3 THEN 'Gold'
    WHEN 4 THEN 'VIP'
    ELSE TierName
END;

UPDATE Branches SET
    BranchName = CASE BranchID
        WHEN 1 THEN 'Vanak Flagship Store'
        WHEN 2 THEN 'Saadat Abad Branch'
        WHEN 3 THEN 'Sajjad Branch'
        ELSE BranchName
    END,
    City = CASE WHEN City = N'تهران' THEN 'Tehran' WHEN City = N'مشهد' THEN 'Mashhad' ELSE City END,
    District = CASE
        WHEN District = N'ونک' THEN 'Vanak'
        WHEN District = N'سعادت‌آباد' THEN 'Saadat Abad'
        WHEN District = N'سجاد' THEN 'Sajjad'
        ELSE District
    END;

UPDATE RewardCatalog
SET RewardTitle = CASE
    WHEN DiscountType = 'Fixed' THEN FORMAT(DiscountValue, 'N0') + ' Toman Discount Voucher'
    WHEN DiscountType = 'Percent' THEN CAST(CAST(DiscountValue AS INT) AS VARCHAR(10)) + '% Off Next Purchase'
    ELSE RewardTitle
END;

UPDATE Members SET
    FullName = CASE MemberID
        WHEN 1  THEN 'Ali Rezaei'
        WHEN 2  THEN 'Sara Mohammadi'
        WHEN 3  THEN 'Amirhossein Karimi'
        WHEN 4  THEN 'Mahsa Ahmadi'
        WHEN 5  THEN 'Reza Hosseini'
        WHEN 6  THEN 'Nima Ghasemi'
        WHEN 7  THEN 'Elham Moradi'
        WHEN 8  THEN 'Pouya Jafari'
        WHEN 9  THEN 'Negar Sharifi'
        WHEN 10 THEN 'Kianoush Sadeghi'
        WHEN 11 THEN 'Fatemeh Akbari'
        WHEN 12 THEN 'Bahram Naderi'
        WHEN 13 THEN 'Maryam Kazemi'
        WHEN 14 THEN 'Hamed Mousavi'
        WHEN 15 THEN 'Zahra Taheri'
        WHEN 16 THEN 'Sina Rahimi'
        WHEN 17 THEN 'Parisa Fathi'
        WHEN 18 THEN 'Arash Yousefi'
        WHEN 19 THEN 'Shima Norouzi'
        WHEN 20 THEN 'Davood Maleki'
        ELSE FullName
    END,
    City = CASE WHEN City = N'تهران' THEN 'Tehran' WHEN City = N'مشهد' THEN 'Mashhad' ELSE City END,
    District = CASE
        WHEN District = N'ونک' THEN 'Vanak'
        WHEN District = N'سعادت‌آباد' THEN 'Saadat Abad'
        WHEN District = N'سجاد' THEN 'Sajjad'
        WHEN District = N'جردن' THEN 'Jordan'
        WHEN District = N'شهرک غرب' THEN 'Shahrak-e Gharb'
        WHEN District = N'احمدآباد' THEN 'Ahmadabad'
        WHEN District = N'وکیل‌آباد' THEN 'Vakilabad'
        ELSE District
    END;

UPDATE s
SET s.MessageBody = CASE s.MessageType
    WHEN 'Welcome' THEN 'Welcome to LoopLoyalty Club, ' + m.FullName + '!'
    WHEN 'ReferralBonus' THEN 'Congrats ' + m.FullName + '! You earned 100 bonus points for referring a friend.'
    WHEN 'TierUpgrade' THEN 'Congrats ' + m.FullName + '! Your membership tier has been upgraded.'
    WHEN 'ChurnWinBack' THEN 'We miss you, ' + m.FullName + '! Visit us soon to claim your win-back reward.'
    ELSE s.MessageBody
END
FROM SMSOutboxQueue AS s
INNER JOIN Members AS m ON s.MemberID = m.MemberID;

IF OBJECT_ID('dbo.SMSOutboxQueue_Archive', 'U') IS NOT NULL
BEGIN
    UPDATE a
    SET a.MessageBody = 'Welcome to LoopLoyalty Club, ' + m.FullName + '!'
    FROM SMSOutboxQueue_Archive AS a
    INNER JOIN Members AS m ON a.MemberID = m.MemberID;
END;
GO

-- ==========================================================
-- 2. Update Triggers to English Messages
-- ==========================================================
CREATE OR ALTER TRIGGER dbo.trg_PreventPurchaseDelete
ON Purchases
INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;
    THROW 50001, 'Security Alert: Physical deletion of purchase records is strictly prohibited!', 1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_PreventPointLedgerDelete
ON PointLedger
INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;
    THROW 50002, 'Security Alert: Physical deletion of point ledger transactions is strictly prohibited!', 1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_AutoUpgradeMemberTier
ON Members
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(TotalLifetimePoints) RETURN;

    DECLARE @Upgrades TABLE (
        MemberID INT, FullName NVARCHAR(100), MobileNumber CHAR(11),
        OldTierID TINYINT, NewTierID TINYINT, NewTierName NVARCHAR(50)
    );

    INSERT INTO @Upgrades (MemberID, FullName, MobileNumber, OldTierID, NewTierID, NewTierName)
    SELECT i.MemberID, i.FullName, i.MobileNumber, i.CurrentTierID, best.TierID, best.TierName
    FROM inserted AS i
    INNER JOIN deleted AS d ON i.MemberID = d.MemberID
    CROSS APPLY (
        SELECT TOP 1 lt.TierID, lt.TierName
        FROM LoyaltyTiers AS lt
        WHERE lt.MinLifetimePoints <= i.TotalLifetimePoints
        ORDER BY lt.MinLifetimePoints DESC
    ) AS best
    WHERE i.TotalLifetimePoints > d.TotalLifetimePoints
      AND best.TierID > i.CurrentTierID;

    IF NOT EXISTS (SELECT 1 FROM @Upgrades) RETURN;

    UPDATE m SET m.CurrentTierID = u.NewTierID
    FROM Members AS m INNER JOIN @Upgrades AS u ON m.MemberID = u.MemberID;

    INSERT INTO TierUpgradeLogs (MemberID, OldTierID, NewTierID)
    SELECT MemberID, OldTierID, NewTierID FROM @Upgrades;

    INSERT INTO SMSOutboxQueue (MemberID, MobileNumber, MessageType, MessageBody, SendStatus)
    SELECT MemberID, MobileNumber, 'TierUpgrade',
           'Congratulations ' + FullName + '! Your loyalty tier has been upgraded to ' + NewTierName + '.',
           'Pending'
    FROM @Upgrades;
END;
GO

-- ==========================================================
-- 3. Update Stored Procedures to English Messages
-- ==========================================================
CREATE OR ALTER PROCEDURE dbo.sp_RegisterMemberWithReferral
    @FullName NVARCHAR(100),
    @MobileNumber CHAR(11),
    @BirthDate DATE = NULL,
    @City NVARCHAR(50),
    @District NVARCHAR(50) = NULL,
    @ReferrerMobile CHAR(11) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @ReferrerID INT = NULL, @ReferrerName NVARCHAR(100) = NULL, @NewMemberID INT, @ReferralBonusPoints INT = 100;
    SET @ReferrerMobile = NULLIF(LTRIM(RTRIM(@ReferrerMobile)), '');

    BEGIN TRY
        BEGIN TRANSACTION;
        IF EXISTS (SELECT 1 FROM Members WHERE MobileNumber = @MobileNumber)
            THROW 50010, 'Error: This mobile number is already registered.', 1;

        IF @ReferrerMobile IS NOT NULL
        BEGIN
            IF @ReferrerMobile = @MobileNumber
                THROW 50011, 'Error: Self-referral is not allowed! You cannot refer yourself.', 1;

            SELECT @ReferrerID = MemberID, @ReferrerName = FullName
            FROM Members WHERE MobileNumber = @ReferrerMobile AND IsActive = 1;

            IF @ReferrerID IS NULL
                THROW 50012, 'Error: Referrer mobile number not found or account is inactive.', 1;
        END

        INSERT INTO Members (FullName, MobileNumber, BirthDate, City, District, CurrentTierID, ReferrerMemberID)
        VALUES (@FullName, @MobileNumber, @BirthDate, @City, @District, 1, @ReferrerID);
        SET @NewMemberID = SCOPE_IDENTITY();

        INSERT INTO SMSOutboxQueue (MemberID, MobileNumber, MessageType, MessageBody, SendStatus)
        VALUES (@NewMemberID, @MobileNumber, 'Welcome', 'Welcome to LoopLoyalty Club, ' + @FullName + '!', 'Pending');

        IF @ReferrerID IS NOT NULL
        BEGIN
            INSERT INTO PointLedger (MemberID, PurchaseID, EventType, PointsDelta, RemainingPoints, ExpiresAt)
            VALUES (@ReferrerID, NULL, 'EarnReferral', @ReferralBonusPoints, @ReferralBonusPoints, CAST(DATEADD(MONTH, 6, GETDATE()) AS DATE));

            UPDATE Members
            SET TotalLifetimePoints = TotalLifetimePoints + @ReferralBonusPoints,
                AvailablePoints = AvailablePoints + @ReferralBonusPoints
            WHERE MemberID = @ReferrerID;

            INSERT INTO SMSOutboxQueue (MemberID, MobileNumber, MessageType, MessageBody, SendStatus)
            VALUES (@ReferrerID, @ReferrerMobile, 'ReferralBonus',
                    'Congrats ' + @ReferrerName + '! You earned 100 bonus points for referring ' + @FullName + '.', 'Pending');
        END

        COMMIT TRANSACTION;
        SELECT @NewMemberID AS NewMemberID, @FullName AS FullName, @MobileNumber AS MobileNumber, @ReferrerID AS ReferrerID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_RecordPurchaseAndAwardPoints
    @MobileNumber CHAR(11),
    @BranchID INT,
    @GrossAmount DECIMAL(18, 0),
    @CouponCode VARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @MemberID INT, @CurrentTierID TINYINT, @CouponID INT = NULL,
            @DiscountType VARCHAR(10), @DiscountValue DECIMAL(18, 0),
            @DiscountAmount DECIMAL(18, 0) = 0, @NetAmount DECIMAL(18, 0),
            @EarnedPoints INT = 0, @NewPurchaseID BIGINT;

    SET @CouponCode = NULLIF(LTRIM(RTRIM(@CouponCode)), '');

    BEGIN TRY
        BEGIN TRANSACTION;
        IF @GrossAmount <= 0
            THROW 50020, 'Error: Purchase amount must be greater than zero.', 1;

        SELECT @MemberID = MemberID, @CurrentTierID = CurrentTierID
        FROM Members WHERE MobileNumber = @MobileNumber AND IsActive = 1;

        IF @MemberID IS NULL
            THROW 50021, 'Error: Member not found or account is inactive.', 1;

        IF NOT EXISTS (SELECT 1 FROM Branches WHERE BranchID = @BranchID AND IsActive = 1)
            THROW 50022, 'Error: Selected branch is invalid or inactive.', 1;

        IF @CouponCode IS NOT NULL
        BEGIN
            DECLARE @CouponOwnerID INT, @IsRedeemed BIT, @CouponExpiresAt DATETIME2;
            SELECT @CouponID = c.CouponID, @CouponOwnerID = c.MemberID, @IsRedeemed = c.IsRedeemed,
                   @CouponExpiresAt = c.ExpiresAt, @DiscountType = r.DiscountType, @DiscountValue = r.DiscountValue
            FROM Coupons AS c
            INNER JOIN RewardCatalog AS r ON c.RewardID = r.RewardID
            WHERE c.CouponCode = @CouponCode;

            IF @CouponID IS NULL THROW 50023, 'Error: Coupon code does not exist.', 1;
            IF @CouponOwnerID <> @MemberID THROW 50024, 'Error: This coupon does not belong to this member!', 1;
            IF @IsRedeemed = 1 THROW 50025, 'Error: This coupon has already been redeemed!', 1;
            IF @CouponExpiresAt <= SYSDATETIME() THROW 50026, 'Error: This coupon has expired!', 1;

            IF @DiscountType = 'Fixed' SET @DiscountAmount = @DiscountValue;
            ELSE IF @DiscountType = 'Percent' SET @DiscountAmount = CAST(FLOOR(@GrossAmount * (@DiscountValue / 100.0)) AS DECIMAL(18, 0));

            IF @DiscountAmount > @GrossAmount SET @DiscountAmount = @GrossAmount;

            UPDATE Coupons SET IsRedeemed = 1, RedeemedAt = SYSDATETIME() WHERE CouponID = @CouponID;
        END

        SET @NetAmount = @GrossAmount - @DiscountAmount;
        SET @EarnedPoints = dbo.fn_CalculatePurchasePoints(@NetAmount, @CurrentTierID);

        INSERT INTO Purchases (MemberID, BranchID, GrossAmount, DiscountAmount, NetAmount, CouponID)
        VALUES (@MemberID, @BranchID, @GrossAmount, @DiscountAmount, @NetAmount, @CouponID);
        SET @NewPurchaseID = SCOPE_IDENTITY();

        IF @EarnedPoints > 0
        BEGIN
            INSERT INTO PointLedger (MemberID, PurchaseID, EventType, PointsDelta, RemainingPoints, ExpiresAt)
            VALUES (@MemberID, @NewPurchaseID, 'EarnPurchase', @EarnedPoints, @EarnedPoints, CAST(DATEADD(MONTH, 6, GETDATE()) AS DATE));

            UPDATE Members
            SET TotalLifetimePoints = TotalLifetimePoints + @EarnedPoints,
                AvailablePoints = AvailablePoints + @EarnedPoints
            WHERE MemberID = @MemberID;
        END

        COMMIT TRANSACTION;
        SELECT @NewPurchaseID AS PurchaseID, @GrossAmount AS GrossAmount, @DiscountAmount AS DiscountAmount,
               @NetAmount AS NetAmount, @EarnedPoints AS EarnedPoints;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_RedeemPointsForCoupon
    @MemberID INT,
    @RewardID INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @AvailablePoints INT, @RequiredPoints INT, @ValidDays INT,
            @RewardTitle NVARCHAR(150), @NewCouponCode VARCHAR(20), @ExpiresAt DATETIME2, @NewCouponID INT;

    BEGIN TRY
        BEGIN TRANSACTION;
        SELECT @AvailablePoints = AvailablePoints FROM Members WHERE MemberID = @MemberID AND IsActive = 1;
        IF @AvailablePoints IS NULL THROW 50030, 'Error: Member not found or inactive.', 1;

        SELECT @RequiredPoints = RequiredPoints, @ValidDays = ValidDays, @RewardTitle = RewardTitle
        FROM RewardCatalog WHERE RewardID = @RewardID AND IsActive = 1;
        IF @RequiredPoints IS NULL THROW 50031, 'Error: Selected reward is invalid or inactive.', 1;

        IF @AvailablePoints < @RequiredPoints
            THROW 50032, 'Error: Insufficient available points to redeem this reward!', 1;

        UPDATE Members SET AvailablePoints = AvailablePoints - @RequiredPoints WHERE MemberID = @MemberID;

        INSERT INTO PointLedger (MemberID, PurchaseID, EventType, PointsDelta, RemainingPoints, ExpiresAt)
        VALUES (@MemberID, NULL, 'Redeem', -@RequiredPoints, 0, NULL);

        SET @NewCouponCode = 'CPN-' + CAST(@MemberID AS VARCHAR(5)) + '-' + UPPER(LEFT(REPLACE(CAST(NEWID() AS VARCHAR(36)), '-', ''), 6));
        SET @ExpiresAt = DATEADD(DAY, @ValidDays, SYSDATETIME());

        INSERT INTO Coupons (CouponCode, MemberID, RewardID, IssuedAt, ExpiresAt, IsRedeemed)
        VALUES (@NewCouponCode, @MemberID, @RewardID, SYSDATETIME(), @ExpiresAt, 0);
        SET @NewCouponID = SCOPE_IDENTITY();

        COMMIT TRANSACTION;
        SELECT @NewCouponID AS CouponID, @NewCouponCode AS CouponCode, @RewardTitle AS RewardTitle,
               @RequiredPoints AS PointsSpent, (@AvailablePoints - @RequiredPoints) AS RemainingAvailablePoints,
               @ExpiresAt AS ExpiresAt;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

PRINT 'All database data, triggers, and stored procedures have been updated to English!';