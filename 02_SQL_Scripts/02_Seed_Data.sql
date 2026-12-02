USE LoyaltyEngineDB;
GO

-- 1. درج ۴ سطح وفاداری (برنزی، نقره‌ای، طلایی، VIP)
INSERT INTO LoyaltyTiers (TierName, MinLifetimePoints, PointMultiplier, PermanentDiscountPercent)
VALUES
    (N'برنزی (Bronze)', 0, 1.00, 0),
    (N'نقره‌ای (Silver)', 500, 1.25, 3),
    (N'طلایی (Gold)', 1500, 1.50, 7),
    (N'ویژه (VIP)', 3000, 2.00, 12);
GO

-- 2. درج ۳ شعبه فروشگاه
INSERT INTO Branches (BranchName, City, District, IsActive)
VALUES
    (N'شعبه مرکزی ونک', N'تهران', N'ونک', 1),
    (N'شعبه سعادت‌آباد', N'تهران', N'سعادت‌آباد', 1),
    (N'شعبه بلوار سجاد', N'مشهد', N'سجاد', 1);
GO

-- 3. درج کاتالوگ جوایز
INSERT INTO RewardCatalog (RewardTitle, RequiredPoints, DiscountType, DiscountValue, ValidDays, IsActive)
VALUES
    (N'بن تخفیف ۱۰۰ هزار تومانی', 100, 'Fixed', 100000, 30, 1),
    (N'بن تخفیف ۲۵۰ هزار تومانی', 220, 'Fixed', 250000, 45, 1),
    (N'کد ۱۰ درصد تخفیف خرید بعدی', 150, 'Percent', 10, 30, 1),
    (N'کد ۲۰ درصد تخفیف ویژه', 350, 'Percent', 20, 60, 1),
    (N'بن هدیه ۵۰۰ هزار تومانی VIP', 500, 'Fixed', 500000, 90, 1);
GO

-- بررسی سریع داده‌های وارد شده
SELECT * FROM LoyaltyTiers;
SELECT * FROM Branches;
SELECT * FROM RewardCatalog;

USE LoyaltyEngineDB;
GO

-- 4. درج ۵ عضو اول (اعضای مستقیم بدون معرف - شناسه‌های ۱ تا ۵)
INSERT INTO Members (FullName, MobileNumber, BirthDate, City, District, CurrentTierID, ReferrerMemberID, TotalLifetimePoints, AvailablePoints, JoinDate)
VALUES
    (N'علی رضایی', '09121000001', '1990-05-12', N'تهران', N'ونک', 4, NULL, 3500, 950, DATEADD(DAY, -200, SYSDATETIME())),
    (N'سارا محمدی', '09121000002', '1994-08-22', N'تهران', N'سعادت‌آباد', 3, NULL, 1850, 520, DATEADD(DAY, -190, SYSDATETIME())),
    (N'امیرحسین کریمی', '09121000003', '1988-11-03', N'مشهد', N'سجاد', 3, NULL, 1650, 410, DATEADD(DAY, -185, SYSDATETIME())),
    (N'مهسا احمدی', '09121000004', '1996-02-14', N'تهران', N'ونک', 2, NULL, 820, 310, DATEADD(DAY, -170, SYSDATETIME())),
    (N'رضا حسینی', '09121000005', '1992-07-19', N'مشهد', N'سجاد', 2, NULL, 740, 260, DATEADD(DAY, -165, SYSDATETIME()));
GO

-- 5. درج ۱۵ عضو بعدی (دارای روابط معرفی به اعضای بالا - شناسه‌های ۶ تا ۲۰)
INSERT INTO Members (FullName, MobileNumber, BirthDate, City, District, CurrentTierID, ReferrerMemberID, TotalLifetimePoints, AvailablePoints, JoinDate)
VALUES
    -- معرفی‌شدگان توسط علی رضایی (MemberID = 1)
    (N'نیما قاسمی', '09121000006', '1995-03-10', N'تهران', N'ونک', 2, 1, 650, 220, DATEADD(DAY, -150, SYSDATETIME())),
    (N'الهام مرادی', '09121000007', '1993-09-25', N'تهران', N'جردن', 2, 1, 580, 180, DATEADD(DAY, -145, SYSDATETIME())),
    (N'پویا جعفری', '09121000008', '1991-12-01', N'تهران', N'سعادت‌آباد', 1, 1, 320, 150, DATEADD(DAY, -140, SYSDATETIME())),
    (N'نگار شریفی', '09121000009', '1998-06-17', N'تهران', N'ونک', 1, 1, 290, 120, DATEADD(DAY, -135, SYSDATETIME())),

    -- معرفی‌شدگان توسط سارا محمدی (MemberID = 2)
    (N'کیانوش صادقی', '09121000010', '1989-04-08', N'تهران', N'سعادت‌آباد', 2, 2, 910, 340, DATEADD(DAY, -130, SYSDATETIME())),
    (N'فاطمه اکبری', '09121000011', '1997-01-29', N'تهران', N'شهرک غرب', 1, 2, 410, 190, DATEADD(DAY, -125, SYSDATETIME())),
    (N'بهرام نادری', '09121000012', '1985-10-11', N'تهران', N'ونک', 1, 2, 250, 100, DATEADD(DAY, -120, SYSDATETIME())),

    -- معرفی‌شدگان توسط امیرحسین کریمی (MemberID = 3)
    (N'مریم کاظمی', '09121000013', '1994-05-05', N'مشهد', N'احمدآباد', 2, 3, 620, 280, DATEADD(DAY, -115, SYSDATETIME())),
    (N'حامد موسوی', '09121000014', '1990-08-14', N'مشهد', N'سجاد', 1, 3, 350, 140, DATEADD(DAY, -110, SYSDATETIME())),
    (N'زهرا طاهری', '09121000015', '1999-11-20', N'مشهد', N'وکیل‌آباد', 1, 3, 210, 90, DATEADD(DAY, -105, SYSDATETIME())),

    -- معرفی‌شدگان توسط مهسا احمدی (MemberID = 4)
    (N'سینا رحیمی', '09121000016', '1996-07-02', N'تهران', N'ونک', 1, 4, 300, 160, DATEADD(DAY, -95, SYSDATETIME())),
    (N'پریسا فتحی', '09121000017', '1995-09-18', N'تهران', N'سعادت‌آباد', 1, 4, 180, 80, DATEADD(DAY, -90, SYSDATETIME())),

    -- اعضای مستقیم جدیدتر (بدون معرف)
    (N'آرش یوسفی', '09121000018', '1992-03-27', N'تهران', N'ونک', 1, NULL, 480, 250, DATEADD(DAY, -80, SYSDATETIME())),
    (N'شیما نوروزی', '09121000019', '1997-12-09', N'مشهد', N'سجاد', 1, NULL, 150, 150, DATEADD(DAY, -60, SYSDATETIME())),
    (N'داوود ملکی', '09121000020', '1987-04-21', N'تهران', N'سعادت‌آباد', 1, NULL, 90, 90, DATEADD(DAY, -30, SYSDATETIME()));
GO

-- بررسی ۲۰ عضو وارد شده
SELECT MemberID, FullName, MobileNumber, City, CurrentTierID, ReferrerMemberID, TotalLifetimePoints, AvailablePoints
FROM Members;

USE LoyaltyEngineDB;
GO

-- 6. درج ۱۰ کد تخفیف (شامل مصرف‌شده، فعال و منقضی‌شده)
INSERT INTO Coupons (CouponCode, MemberID, RewardID, IssuedAt, ExpiresAt, IsRedeemed, RedeemedAt)
VALUES
    -- ۳ کوپن مصرف‌شده (شناسه‌های ۱ تا ۳)
    ('CPN-USED-001', 1, 1, DATEADD(DAY, -70, SYSDATETIME()), DATEADD(DAY, -40, SYSDATETIME()), 1, DATEADD(DAY, -50, SYSDATETIME())),
    ('CPN-USED-002', 2, 3, DATEADD(DAY, -50, SYSDATETIME()), DATEADD(DAY, -20, SYSDATETIME()), 1, DATEADD(DAY, -35, SYSDATETIME())),
    ('CPN-USED-003', 3, 2, DATEADD(DAY, -100, SYSDATETIME()), DATEADD(DAY, -55, SYSDATETIME()), 1, DATEADD(DAY, -80, SYSDATETIME())),

    -- ۵ کوپن فعال و آماده مصرف (شناسه‌های ۴ تا ۸)
    ('CPN-ACTV-004', 1, 4, DATEADD(DAY, -5, SYSDATETIME()), DATEADD(DAY, 55, SYSDATETIME()), 0, NULL),
    ('CPN-ACTV-005', 4, 1, DATEADD(DAY, -3, SYSDATETIME()), DATEADD(DAY, 27, SYSDATETIME()), 0, NULL),
    ('CPN-ACTV-006', 6, 3, DATEADD(DAY, -10, SYSDATETIME()), DATEADD(DAY, 20, SYSDATETIME()), 0, NULL),
    ('CPN-ACTV-007', 10, 2, DATEADD(DAY, -2, SYSDATETIME()), DATEADD(DAY, 43, SYSDATETIME()), 0, NULL),
    ('CPN-ACTV-008', 18, 1, DATEADD(DAY, -4, SYSDATETIME()), DATEADD(DAY, 26, SYSDATETIME()), 0, NULL),

    -- ۲ کوپن تاریخ‌گذشته و مصرف‌نشده (شناسه‌های ۹ و ۱۰)
    ('CPN-EXPR-009', 5, 1, DATEADD(DAY, -60, SYSDATETIME()), DATEADD(DAY, -30, SYSDATETIME()), 0, NULL),
    ('CPN-EXPR-010', 13, 3, DATEADD(DAY, -45, SYSDATETIME()), DATEADD(DAY, -15, SYSDATETIME()), 0, NULL);
GO

-- 7. درج ۴۰ خرید واقعی در بازه‌های چندماهه
INSERT INTO Purchases (MemberID, BranchID, GrossAmount, DiscountAmount, NetAmount, CouponID, PurchaseDate)
VALUES
    -- خریدهای علی رضایی (Member 1 - مشتری VIP فعال)
    (1, 1, 2500000, 0, 2500000, NULL, DATEADD(DAY, -110, SYSDATETIME())),
    (1, 1, 3000000, 100000, 2900000, 1, DATEADD(DAY, -50, SYSDATETIME())),
    (1, 2, 2200000, 0, 2200000, NULL, DATEADD(DAY, -20, SYSDATETIME())),
    (1, 1, 3500000, 0, 3500000, NULL, DATEADD(DAY, -5, SYSDATETIME())),

    -- خریدهای سارا محمدی (Member 2 - دارای افت رفتاری در ۳۰ روز اخیر)
    (2, 2, 1500000, 0, 1500000, NULL, DATEADD(DAY, -105, SYSDATETIME())),
    (2, 2, 1800000, 0, 1800000, NULL, DATEADD(DAY, -75, SYSDATETIME())),
    (2, 1, 1600000, 160000, 1440000, 2, DATEADD(DAY, -35, SYSDATETIME())),
    (2, 2, 300000, 0, 300000, NULL, DATEADD(DAY, -10, SYSDATETIME())),

    -- خریدهای امیرحسین کریمی (Member 3 - طلایی در آستانه ریزش، بیش از ۴۵ روز بدون خرید)
    (3, 3, 2000000, 0, 2000000, NULL, DATEADD(DAY, -115, SYSDATETIME())),
    (3, 3, 2400000, 250000, 2150000, 3, DATEADD(DAY, -80, SYSDATETIME())),
    (3, 3, 1900000, 0, 1900000, NULL, DATEADD(DAY, -50, SYSDATETIME())),

    -- خریدهای مهسا احمدی (Member 4 - در آستانه ریزش، آخرین خرید ۵۵ روز پیش)
    (4, 1, 900000, 0, 900000, NULL, DATEADD(DAY, -110, SYSDATETIME())),
    (4, 2, 1200000, 0, 1200000, NULL, DATEADD(DAY, -75, SYSDATETIME())),
    (4, 1, 850000, 0, 850000, NULL, DATEADD(DAY, -55, SYSDATETIME())),

    -- خریدهای رضا حسینی (Member 5 - در آستانه ریزش، آخرین خرید ۶۰ روز پیش)
    (5, 3, 1100000, 0, 1100000, NULL, DATEADD(DAY, -105, SYSDATETIME())),
    (5, 3, 950000, 0, 950000, NULL, DATEADD(DAY, -60, SYSDATETIME())),

    -- خریدهای معرفی‌شدگان علی (Members 6 تا 9)
    (6, 1, 800000, 0, 800000, NULL, DATEADD(DAY, -90, SYSDATETIME())),
    (6, 1, 1100000, 0, 1100000, NULL, DATEADD(DAY, -25, SYSDATETIME())),
    (6, 2, 750000, 0, 750000, NULL, DATEADD(DAY, -7, SYSDATETIME())),

    -- الهام مرادی (Member 7 - دارای افت رفتاری در ۳۰ روز اخیر)
    (7, 1, 900000, 0, 900000, NULL, DATEADD(DAY, -100, SYSDATETIME())),
    (7, 2, 1100000, 0, 1100000, NULL, DATEADD(DAY, -70, SYSDATETIME())),
    (7, 1, 950000, 0, 950000, NULL, DATEADD(DAY, -40, SYSDATETIME())),
    (7, 1, 200000, 0, 200000, NULL, DATEADD(DAY, -12, SYSDATETIME())),

    (8, 2, 600000, 0, 600000, NULL, DATEADD(DAY, -65, SYSDATETIME())),
    (8, 2, 700000, 0, 700000, NULL, DATEADD(DAY, -15, SYSDATETIME())),
    (9, 1, 500000, 0, 500000, NULL, DATEADD(DAY, -48, SYSDATETIME())),
    (9, 1, 650000, 0, 650000, NULL, DATEADD(DAY, -18, SYSDATETIME())),

    -- خریدهای معرفی‌شدگان سارا (Members 10 تا 12)
    (10, 2, 1400000, 0, 1400000, NULL, DATEADD(DAY, -85, SYSDATETIME())),
    (10, 2, 1600000, 0, 1600000, NULL, DATEADD(DAY, -38, SYSDATETIME())),
    (10, 1, 1300000, 0, 1300000, NULL, DATEADD(DAY, -8, SYSDATETIME())),
    (11, 2, 550000, 0, 550000, NULL, DATEADD(DAY, -52, SYSDATETIME())),
    (11, 2, 480000, 0, 480000, NULL, DATEADD(DAY, -14, SYSDATETIME())),
    (12, 1, 400000, 0, 400000, NULL, DATEADD(DAY, -28, SYSDATETIME())),

    -- خریدهای معرفی‌شدگان امیرحسین (Members 13 تا 15)
    (13, 3, 1200000, 0, 1200000, NULL, DATEADD(DAY, -78, SYSDATETIME())),
    (13, 3, 1050000, 0, 1050000, NULL, DATEADD(DAY, -19, SYSDATETIME())),
    (14, 3, 620000, 0, 620000, NULL, DATEADD(DAY, -33, SYSDATETIME())),
    (15, 3, 450000, 0, 450000, NULL, DATEADD(DAY, -22, SYSDATETIME())),

    -- خریدهای سایر اعضا (Members 16 تا 18 — عضو ۲۰ بدون خرید می‌ماند)
    (16, 1, 780000, 0, 780000, NULL, DATEADD(DAY, -26, SYSDATETIME())),
    (17, 2, 520000, 0, 520000, NULL, DATEADD(DAY, -16, SYSDATETIME())),
    (18, 1, 900000, 0, 900000, NULL, DATEADD(DAY, -9, SYSDATETIME()));
GO

-- 8. درج سوابق دفتر کل امتیازها (شامل کسب، مصرف و چند امتیاز منقضی‌شده برای تست)
INSERT INTO PointLedger (MemberID, PurchaseID, EventType, PointsDelta, RemainingPoints, ExpiresAt, CreatedAt)
VALUES
    -- امتیازهای معتبر و جاری
    (1, 1, 'EarnPurchase', 500, 400, CAST(DATEADD(DAY, 90, GETDATE()) AS DATE), DATEADD(DAY, -110, SYSDATETIME())),
    (1, 2, 'EarnPurchase', 580, 550, CAST(DATEADD(DAY, 130, GETDATE()) AS DATE), DATEADD(DAY, -50, SYSDATETIME())),
    (1, NULL, 'EarnReferral', 100, 0, CAST(DATEADD(DAY, 60, GETDATE()) AS DATE), DATEADD(DAY, -140, SYSDATETIME())),
    (1, NULL, 'Redeem', -100, 0, NULL, DATEADD(DAY, -70, SYSDATETIME())),
    (1, NULL, 'Redeem', -350, 0, NULL, DATEADD(DAY, -5, SYSDATETIME())),
    (2, 5, 'EarnPurchase', 225, 225, CAST(DATEADD(DAY, 75, GETDATE()) AS DATE), DATEADD(DAY, -105, SYSDATETIME())),
    (2, 6, 'EarnPurchase', 270, 270, CAST(DATEADD(DAY, 105, GETDATE()) AS DATE), DATEADD(DAY, -75, SYSDATETIME())),
    (2, NULL, 'Redeem', -150, 0, NULL, DATEADD(DAY, -50, SYSDATETIME())),
    (3, 9, 'EarnPurchase', 300, 300, CAST(DATEADD(DAY, 65, GETDATE()) AS DATE), DATEADD(DAY, -115, SYSDATETIME())),
    (3, NULL, 'Redeem', -220, 0, NULL, DATEADD(DAY, -100, SYSDATETIME())),
    (18, 40, 'EarnPurchase', 90, 90, CAST(DATEADD(DAY, 170, GETDATE()) AS DATE), DATEADD(DAY, -9, SYSDATETIME())),

    -- ۳ ردیف امتیاز تاریخ‌گذشته با مانده مثبت (مخصوص تست رویه انقضای امتیازها)
    (4, 12, 'EarnPurchase', 110, 80, CAST(DATEADD(DAY, -15, GETDATE()) AS DATE), DATEADD(DAY, -110, SYSDATETIME())),
    (5, 15, 'EarnPurchase', 130, 60, CAST(DATEADD(DAY, -10, GETDATE()) AS DATE), DATEADD(DAY, -105, SYSDATETIME())),
    (19, NULL, 'BirthdayBonus', 50, 50, CAST(DATEADD(DAY, -5, GETDATE()) AS DATE), DATEADD(DAY, -60, SYSDATETIME()));
GO

-- 9. درج پیامک‌های نمونه (شامل ۳ پیامک ارسال‌شده قدیمی‌تر از ۶ ماه برای تست آرشیو)
INSERT INTO SMSOutboxQueue (MemberID, MobileNumber, MessageType, MessageBody, SendStatus, CreatedAt)
VALUES
    (1, '09121000001', 'Welcome', N'علی رضایی عزیز، به باشگاه مشتریان ما خوش آمدید!', 'Sent', DATEADD(DAY, -200, SYSDATETIME())),
    (2, '09121000002', 'Welcome', N'سارا محمدی عزیز، عضویت شما با موفقیت انجام شد.', 'Sent', DATEADD(DAY, -190, SYSDATETIME())),
    (3, '09121000003', 'Welcome', N'امیرحسین کریمی عزیز، به باشگاه مشتریان خوش آمدید!', 'Sent', DATEADD(DAY, -185, SYSDATETIME())),
    (1, '09121000001', 'ReferralBonus', N'تبریک! بابت معرفی دوست خود امتیاز هدیه دریافت کردید.', 'Sent', DATEADD(DAY, -140, SYSDATETIME())),
    (18, '09121000018', 'Welcome', N'آرش یوسفی عزیز، به باشگاه مشتریان خوش آمدید!', 'Pending', DATEADD(DAY, -2, SYSDATETIME()));
GO

-- شمارش نهایی رکوردهای کل جداول برای اطمینان از تکمیل فاز ۱
SELECT 'LoyaltyTiers' AS TableName, COUNT(*) AS RecordCount FROM LoyaltyTiers
UNION ALL SELECT 'Branches', COUNT(*) FROM Branches
UNION ALL SELECT 'RewardCatalog', COUNT(*) FROM RewardCatalog
UNION ALL SELECT 'Members', COUNT(*) FROM Members
UNION ALL SELECT 'Coupons', COUNT(*) FROM Coupons
UNION ALL SELECT 'Purchases', COUNT(*) FROM Purchases
UNION ALL SELECT 'PointLedger', COUNT(*) FROM PointLedger
UNION ALL SELECT 'SMSOutboxQueue', COUNT(*) FROM SMSOutboxQueue;