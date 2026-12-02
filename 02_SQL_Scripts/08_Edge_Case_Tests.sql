USE LoyaltyEngineDB;
GO

PRINT N'======================================================';
PRINT N'شروع تست سناریوهای بحرانی (Edge Cases) برای جلسه دفاع';
PRINT N'======================================================';
GO

-- ----------------------------------------------------------
-- تست ۱-الف: تلاش برای استفاده مجدد از کوپن مصرف‌شده (CPN-USED-001)
-- ----------------------------------------------------------
BEGIN TRY
    EXEC dbo.sp_RecordPurchaseAndAwardPoints
        @MobileNumber = '09121000001',
        @BranchID = 1,
        @GrossAmount = 500000,
        @CouponCode = 'CPN-USED-001';
END TRY
BEGIN CATCH
    PRINT N'✅ تست ۱-الف موفق (کوپن مصرف‌شده رد شد): ' + ERROR_MESSAGE();
END CATCH;
GO

-- ----------------------------------------------------------
-- تست ۱-ب: تلاش برای استفاده از کوپن تاریخ‌گذشته (CPN-EXPR-009)
-- ----------------------------------------------------------
BEGIN TRY
    EXEC dbo.sp_RecordPurchaseAndAwardPoints
        @MobileNumber = '09121000005',
        @BranchID = 3,
        @GrossAmount = 500000,
        @CouponCode = 'CPN-EXPR-009';
END TRY
BEGIN CATCH
    PRINT N'✅ تست ۱-ب موفق (کوپن منقضی رد شد): ' + ERROR_MESSAGE();
END CATCH;
GO

-- ----------------------------------------------------------
-- تست ۱-ج: تلاش برای استفاده از کوپن متعلق به عضو دیگر (CPN-ACTV-004 مال عضو ۱ است)
-- ----------------------------------------------------------
BEGIN TRY
    EXEC dbo.sp_RecordPurchaseAndAwardPoints
        @MobileNumber = '09121000002',
        @BranchID = 2,
        @GrossAmount = 500000,
        @CouponCode = 'CPN-ACTV-004';
END TRY
BEGIN CATCH
    PRINT N'✅ تست ۱-ج موفق (کوپن متعلق به غیر رد شد): ' + ERROR_MESSAGE();
END CATCH;
GO

-- ----------------------------------------------------------
-- تست ۲: تلاش برای خودمعرفی (Self-Referral)
-- ----------------------------------------------------------
BEGIN TRY
    EXEC dbo.sp_RegisterMemberWithReferral
        @FullName = N'کاربر تستی متقلب',
        @MobileNumber = '09129999999',
        @City = N'تهران',
        @ReferrerMobile = '09129999999';
END TRY
BEGIN CATCH
    PRINT N'✅ تست ۲ موفق (خودمعرفی مسدود شد): ' + ERROR_MESSAGE();
END CATCH;
GO

-- ----------------------------------------------------------
-- تست ۳: تلاش برای تبدیل امتیاز بیش از موجودی (عضو ۲۰ فقط ۹۰ امتیاز دارد)
-- ----------------------------------------------------------
BEGIN TRY
    EXEC dbo.sp_RedeemPointsForCoupon
        @MemberID = 20,
        @RewardID = 1; -- جایزه ۱ نیاز به ۱۰۰ امتیاز دارد
END TRY
BEGIN CATCH
    PRINT N'✅ تست ۳ موفق (جلوگیری از منفی شدن امتیاز): ' + ERROR_MESSAGE();
END CATCH;
GO

-- ----------------------------------------------------------
-- تست ۴: تست ارتقای خودکار سطح با ثبت خرید (آرش یوسفی با ۴۸۰ امتیاز -> عبور از ۵۰۰)
-- ----------------------------------------------------------
BEGIN TRANSACTION;

    EXEC dbo.sp_RecordPurchaseAndAwardPoints
        @MobileNumber = '09121000018',
        @BranchID = 1,
        @GrossAmount = 500000; -- ۵۰ امتیاز می‌گیرد و جمع امتیازش می‌شود ۵۳۰ (سطح نقره‌ای)

    PRINT N'✅ تست ۴: بررسی ارتقای خودکار آرش یوسفی در تب Results (سطح ۲ + لاگ + پیامک)';
    SELECT MemberID, FullName, CurrentTierID, TotalLifetimePoints FROM Members WHERE MemberID = 18;
    SELECT * FROM TierUpgradeLogs WHERE MemberID = 18;
    SELECT TOP 1 * FROM SMSOutboxQueue WHERE MemberID = 18 ORDER BY SMSID DESC;

ROLLBACK TRANSACTION;
GO

-- ----------------------------------------------------------
-- تست ۵: تست انقضای امتیازها و جلوگیری از ساخت کوپن پس از انقضا
-- ----------------------------------------------------------
BEGIN TRANSACTION;

    -- اجرای انقضای امتیازها (۵۰ امتیاز شیما نوروزی منقضی می‌شود و موجودی‌اش از ۱۵۰ به ۱۰۰ می‌رسد)
    EXEC dbo.sp_ExpireOutdatedPoints;

    -- حالا شیما تلاش می‌کند جایزه شماره ۳ (۱۵۰ امتیازی) را بگیرد -> باید رد شود!
    BEGIN TRY
        EXEC dbo.sp_RedeemPointsForCoupon
            @MemberID = 19,
            @RewardID = 3;
    END TRY
    BEGIN CATCH
        PRINT N'✅ تست ۵ موفق (پس از انقضای امتیاز، ساخت کوپن رد شد): ' + ERROR_MESSAGE();
    END CATCH;

IF @@TRANCOUNT > 0
    ROLLBACK TRANSACTION;
GO

-- ----------------------------------------------------------
-- تست ۶: تلاش برای حذف فیزیکی سابقه خرید و دفتر کل امتیازها
-- ----------------------------------------------------------
BEGIN TRY
    DELETE FROM Purchases WHERE PurchaseID = 1;
END TRY
BEGIN CATCH
    PRINT N'✅ تست ۶-الف موفق (حذف از Purchases مسدود شد): ' + ERROR_MESSAGE();
END CATCH;

BEGIN TRY
    DELETE FROM PointLedger WHERE LedgerID = 1;
END TRY
BEGIN CATCH
    PRINT N'✅ تست ۶-ب موفق (حذف از PointLedger مسدود شد): ' + ERROR_MESSAGE();
END CATCH;
GO