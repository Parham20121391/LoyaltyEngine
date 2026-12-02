USE LoyaltyEngineDB;
GO

-- ==========================================================
-- بخش ۱: ایندکس‌گذاری برای افزایش سرعت جستجو و گزارش‌ها
-- ==========================================================

-- ۱. ایندکس یکتا روی شماره موبایل (برای جستجوی آنی در میز صندوقدار)
CREATE UNIQUE NONCLUSTERED INDEX IX_Members_MobileNumber
ON dbo.Members (MobileNumber);
GO

-- ۲. ایندکس یکتا روی کد تخفیف (برای اعتبارسنجی سریع کوپن در صندوق)
CREATE UNIQUE NONCLUSTERED INDEX IX_Coupons_CouponCode
ON dbo.Coupons (CouponCode);
GO

-- ۳. ایندکس ترکیبی روی خریدها (برای سرعت بالای کوئری‌های تشخیص ریزش)
CREATE NONCLUSTERED INDEX IX_Purchases_Member_Date
ON dbo.Purchases (MemberID, PurchaseDate DESC);
GO

-- ۴. ایندکس ترکیبی روی دفتر کل امتیازها (برای تسریع فرآیند انقضای امتیازها)
CREATE NONCLUSTERED INDEX IX_PointLedger_Expiry
ON dbo.PointLedger (ExpiresAt, RemainingPoints);
GO

-- ==========================================================
-- بخش ۲: آرشیوسازی پیامک‌های ارسال‌شده قدیمی‌تر از ۶ ماه
-- ==========================================================

-- مرحله الف: ایجاد اولیه جدول آرشیو با SELECT INTO (فقط اگر جدول هنوز وجود ندارد)
IF OBJECT_ID('dbo.SMSOutboxQueue_Archive', 'U') IS NULL
BEGIN
    SELECT
        ISNULL(SMSID, 0) AS SMSID,
        MemberID,
        MobileNumber,
        MessageType,
        MessageBody,
        SendStatus,
        CreatedAt
    INTO dbo.SMSOutboxQueue_Archive
    FROM dbo.SMSOutboxQueue
    WHERE SendStatus = 'Sent'
      AND CreatedAt < DATEADD(MONTH, -6, SYSDATETIME());
END;
GO

-- مرحله ب: انتقال دوره‌ای بدون تکرار با INSERT INTO SELECT و NOT EXISTS
INSERT INTO dbo.SMSOutboxQueue_Archive (SMSID, MemberID, MobileNumber, MessageType, MessageBody, SendStatus, CreatedAt)
SELECT
    s.SMSID,
    s.MemberID,
    s.MobileNumber,
    s.MessageType,
    s.MessageBody,
    s.SendStatus,
    s.CreatedAt
FROM dbo.SMSOutboxQueue AS s
WHERE s.SendStatus = 'Sent'
  AND s.CreatedAt < DATEADD(MONTH, -6, SYSDATETIME())
  AND NOT EXISTS (
      SELECT 1
      FROM dbo.SMSOutboxQueue_Archive AS a
      WHERE a.SMSID = s.SMSID
  );
GO

-- بررسی پیامک‌های منتقل‌شده به جدول آرشیو (باید ۳ پیامک قدیمی‌تر از ۶ ماه را نشان دهد)
SELECT * FROM dbo.SMSOutboxQueue_Archive;
GO

-- ==========================================================
-- بخش ۳: استراتژی پشتیبان‌گیری (Full Backup و Differential Backup)
-- ==========================================================

-- ۱. تهیه نسخه پشتیبان کامل (ذخیره در پوشه پیش‌فرض و مجاز SQL Server)
BACKUP DATABASE LoyaltyEngineDB
TO DISK = N'LoyaltyEngineDB_Full.bak'
WITH INIT, STATS = 10;
GO

-- ۲. تهیه نسخه پشتیبان تفاضلی (فقط تغییرات بعد از آخرین بکاپ کامل)
BACKUP DATABASE LoyaltyEngineDB
TO DISK = N'LoyaltyEngineDB_Diff.bak'
WITH DIFFERENTIAL, INIT, STATS = 10;
GO

-- نمایش آدرس دقیق پوشه‌ای که فایل‌های بکاپ در آن ذخیره شدند
SELECT SERVERPROPERTY('InstanceDefaultBackupPath') AS DefaultBackupFolder;