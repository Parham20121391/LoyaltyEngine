USE LoyaltyEngineDB;
GO

-- ==========================================================
-- 1. تریگر امنیتی: ممانعت از حذف فیزیکی سوابق خرید (Purchases)
-- ==========================================================
CREATE TRIGGER dbo.trg_PreventPurchaseDelete
ON Purchases
INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;
    THROW 50001, N'هشدار امنیتی: امکان حذف فیزیکی سوابق خرید از سیستم وجود ندارد!', 1;
END;
GO

-- ==========================================================
-- 2. تریگر امنیتی: ممانعت از حذف فیزیکی دفتر کل امتیازها (PointLedger)
-- ==========================================================
CREATE TRIGGER dbo.trg_PreventPointLedgerDelete
ON PointLedger
INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;
    THROW 50002, N'هشدار امنیتی: امکان حذف فیزیکی تراکنش‌های امتیازی وجود ندارد!', 1;
END;
GO

-- ==========================================================
-- 3. تریگر هوشمند: ارتقای خودکار سطح عضویت + ثبت لاگ + صف پیامک
-- ==========================================================
CREATE TRIGGER dbo.trg_AutoUpgradeMemberTier
ON Members
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- فقط زمانی اجرا شود که ستون TotalLifetimePoints تغییر کرده باشد
    IF NOT UPDATE(TotalLifetimePoints)
        RETURN;

    -- یک جدول موقت در حافظه برای نگهداری اعضایی که واجد شرایط ارتقای سطح شده‌اند
    DECLARE @Upgrades TABLE (
        MemberID INT,
        FullName NVARCHAR(100),
        MobileNumber CHAR(11),
        OldTierID TINYINT,
        NewTierID TINYINT,
        NewTierName NVARCHAR(50)
    );

    -- پیدا کردن بالاترین سطحی که عضو بر اساس امتیاز جدیدش به آن رسیده است
    INSERT INTO @Upgrades (MemberID, FullName, MobileNumber, OldTierID, NewTierID, NewTierName)
    SELECT
        i.MemberID,
        i.FullName,
        i.MobileNumber,
        i.CurrentTierID AS OldTierID,
        best.TierID AS NewTierID,
        best.TierName AS NewTierName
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

    -- اگر هیچ عضوی ارتقای سطح نداشت، خارج شو
    IF NOT EXISTS (SELECT 1 FROM @Upgrades)
        RETURN;

    -- الف) به‌روزرسانی سطح فعلی عضو در جدول Members
    UPDATE m
    SET m.CurrentTierID = u.NewTierID
    FROM Members AS m
    INNER JOIN @Upgrades AS u ON m.MemberID = u.MemberID;

    -- ب) ثبت تاریخچه ارتقای سطح در جدول TierUpgradeLogs
    INSERT INTO TierUpgradeLogs (MemberID, OldTierID, NewTierID)
    SELECT MemberID, OldTierID, NewTierID
    FROM @Upgrades;

    -- ج) قرار دادن پیامک تبریک در صف ارسال SMSOutboxQueue
    INSERT INTO SMSOutboxQueue (MemberID, MobileNumber, MessageType, MessageBody, SendStatus)
    SELECT
        MemberID,
        MobileNumber,
        'TierUpgrade',
        FullName + N' عزیز، تبریک! سطح عضویت شما در باشگاه مشتریان به «' + NewTierName + N'» ارتقا یافت.',
        'Pending'
    FROM @Upgrades;
END;
GO