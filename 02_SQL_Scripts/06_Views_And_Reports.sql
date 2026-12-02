USE LoyaltyEngineDB;
GO

-- ==========================================================
-- 1. نمای درخت شبکه معرفی دوستان (Self-Join + COALESCE)
-- ==========================================================
CREATE VIEW dbo.vw_ReferralNetworkTree
AS
SELECT
    m.MemberID,
    m.FullName AS MemberName,
    m.MobileNumber AS MemberMobile,
    m.City,
    COALESCE(ref.FullName, N'Direct / Organic') AS ReferrerName,
    COALESCE(ref.MobileNumber, '-') AS ReferrerMobile,
    m.JoinDate
FROM Members AS m
LEFT JOIN Members AS ref ON m.ReferrerMemberID = ref.MemberID;
GO

-- ==========================================================
-- 2. نمای کمپین بازگشت مشتریان در آستانه ریزش (DATEDIFF + CASE)
-- ==========================================================
CREATE VIEW dbo.vw_ChurnWinBackTargets
AS
SELECT
    m.MemberID,
    m.FullName,
    m.MobileNumber,
    lt.TierName,
    COUNT(p.PurchaseID) AS TotalPurchases,
    SUM(p.NetAmount) AS TotalNetSpent,
    MAX(p.PurchaseDate) AS LastPurchaseDate,
    DATEDIFF(DAY, MAX(p.PurchaseDate), SYSDATETIME()) AS DaysInactive,
    CASE
        WHEN m.CurrentTierID >= 3 THEN 'VIP Win-Back'
        ELSE 'Standard Win-Back'
    END AS CampaignPriority
FROM Members AS m
INNER JOIN LoyaltyTiers AS lt ON m.CurrentTierID = lt.TierID
INNER JOIN Purchases AS p ON m.MemberID = p.MemberID
WHERE m.IsActive = 1
GROUP BY m.MemberID, m.FullName, m.MobileNumber, lt.TierName, m.CurrentTierID
HAVING COUNT(p.PurchaseID) >= 2
   AND DATEDIFF(DAY, MAX(p.PurchaseDate), SYSDATETIME()) > 45;
GO

-- ==========================================================
-- 3. نمای کدهای تخفیف فعال و آماده مصرف اعضا
-- ==========================================================
CREATE VIEW dbo.vw_ActiveMemberCoupons
AS
SELECT
    c.CouponID,
    c.CouponCode,
    m.FullName AS MemberName,
    m.MobileNumber,
    r.RewardTitle,
    r.DiscountType,
    r.DiscountValue,
    c.ExpiresAt,
    DATEDIFF(DAY, SYSDATETIME(), c.ExpiresAt) AS DaysUntilExpiry
FROM Coupons AS c
INNER JOIN Members AS m ON c.MemberID = m.MemberID
INNER JOIN RewardCatalog AS r ON c.RewardID = r.RewardID
WHERE c.IsRedeemed = 0
  AND c.ExpiresAt > SYSDATETIME();
GO

USE LoyaltyEngineDB;
GO

-- ==========================================================
-- گزارش ۱: رتبه‌بندی پرخریدترین مشتریان (Whales) در هر شهر با DENSE_RANK
-- ==========================================================
WITH MemberSpending AS (
    SELECT
        m.MemberID,
        m.FullName,
        m.City,
        lt.TierName,
        SUM(p.NetAmount) AS TotalNetSpent
    FROM Members AS m
    INNER JOIN LoyaltyTiers AS lt ON m.CurrentTierID = lt.TierID
    INNER JOIN Purchases AS p ON m.MemberID = p.MemberID
    GROUP BY m.MemberID, m.FullName, m.City, lt.TierName
)
SELECT
    City,
    DENSE_RANK() OVER (PARTITION BY City ORDER BY TotalNetSpent DESC) AS CityRank,
    FullName,
    TierName,
    TotalNetSpent
FROM MemberSpending
ORDER BY City, CityRank;
GO

-- ==========================================================
-- گزارش ۲: رتبه‌بندی شعب فروشگاه بر اساس مجموع فروش در هر ماه با ROW_NUMBER
-- ==========================================================
WITH MonthlyBranchSales AS (
    SELECT
        FORMAT(p.PurchaseDate, 'yyyy-MM') AS SalesMonth,
        b.BranchName,
        b.City,
        COUNT(p.PurchaseID) AS TotalOrders,
        SUM(p.NetAmount) AS MonthlyNetSales
    FROM Purchases AS p
    INNER JOIN Branches AS b ON p.BranchID = b.BranchID
    GROUP BY FORMAT(p.PurchaseDate, 'yyyy-MM'), b.BranchName, b.City
)
SELECT
    SalesMonth,
    ROW_NUMBER() OVER (PARTITION BY SalesMonth ORDER BY MonthlyNetSales DESC) AS BranchRank,
    BranchName,
    City,
    TotalOrders,
    MonthlyNetSales
FROM MonthlyBranchSales
ORDER BY SalesMonth DESC, BranchRank;
GO

-- ==========================================================
-- گزارش ۳: تشخیص افت رفتاری (Behavioral Churn) با ALL و NOT EXISTS
-- ==========================================================
WITH Last30Days AS (
    SELECT
        MemberID,
        SUM(NetAmount) AS Recent30DaysSpent
    FROM Purchases
    WHERE DATEDIFF(DAY, PurchaseDate, SYSDATETIME()) <= 30
    GROUP BY MemberID
)
SELECT
    m.MemberID,
    m.FullName,
    m.MobileNumber,
    l.Recent30DaysSpent
FROM Members AS m
INNER JOIN Last30Days AS l ON m.MemberID = l.MemberID
WHERE
    -- اطمینان از اینکه مشتری در ۳ ماه قبل هم حداقل یک خرید داشته است
    EXISTS (
        SELECT 1
        FROM Purchases AS p_hist
        WHERE p_hist.MemberID = m.MemberID
          AND DATEDIFF(DAY, p_hist.PurchaseDate, SYSDATETIME()) BETWEEN 31 AND 120
    )
    -- خرید ۳۰ روز اخیر اکیداً کمتر از تمام دوره‌های ماهانه ۳ ماه قبل باشد
    AND l.Recent30DaysSpent < ALL (
        SELECT SUM(p_prev.NetAmount)
        FROM Purchases AS p_prev
        WHERE p_prev.MemberID = m.MemberID
          AND DATEDIFF(DAY, p_prev.PurchaseDate, SYSDATETIME()) BETWEEN 31 AND 120
        GROUP BY (DATEDIFF(DAY, p_prev.PurchaseDate, SYSDATETIME()) - 1) / 30
    )
    -- و همزمان هیچ کد تخفیف فعال و استفاده‌نشده‌ای در حسابش نباشد
    AND NOT EXISTS (
        SELECT 1
        FROM Coupons AS c
        WHERE c.MemberID = m.MemberID
          AND c.IsRedeemed = 0
          AND c.ExpiresAt > SYSDATETIME()
    );
GO

-- ==========================================================
-- گزارش ۴: سفیران برند (Top Advocates) با EXISTS
-- ==========================================================
SELECT
    ref.MemberID,
    ref.FullName AS AdvocateName,
    ref.MobileNumber,
    COUNT(m.MemberID) AS ActiveReferredFriendsCount
FROM Members AS ref
INNER JOIN Members AS m ON m.ReferrerMemberID = ref.MemberID
WHERE EXISTS (
    SELECT 1
    FROM Purchases AS p
    WHERE p.MemberID = m.MemberID
)
GROUP BY ref.MemberID, ref.FullName, ref.MobileNumber
HAVING COUNT(m.MemberID) >= 3
ORDER BY ActiveReferredFriendsCount DESC;
GO

-- ==========================================================
-- گزارش ۵: تراز ماهانه بدهی امتیازی کسب‌وکار با UNION ALL و GROUP BY
-- ==========================================================
SELECT
    ReportMonth,
    PointCategory,
    SUM(TotalPoints) AS TotalPoints
FROM (
    -- بخش ۱: امتیازهای صادرشده (بدهی فروشگاه به مشتریان)
    SELECT
        FORMAT(CreatedAt, 'yyyy-MM') AS ReportMonth,
        N'صادرشده (بدهی باشگاه)' AS PointCategory,
        PointsDelta AS TotalPoints
    FROM PointLedger
    WHERE PointsDelta > 0

    UNION ALL

    -- بخش ۲: امتیازهای مصرف‌شده (تبدیل به کوپن)
    SELECT
        FORMAT(CreatedAt, 'yyyy-MM') AS ReportMonth,
        N'مصرف‌شده (تبدیل به کوپن)' AS PointCategory,
        ABS(PointsDelta) AS TotalPoints
    FROM PointLedger
    WHERE EventType = 'Redeem'

    UNION ALL

    -- بخش ۳: امتیازهای منقضی‌شده
    SELECT
        FORMAT(CreatedAt, 'yyyy-MM') AS ReportMonth,
        N'منقضی‌شده' AS PointCategory,
        ABS(PointsDelta) AS TotalPoints
    FROM PointLedger
    WHERE EventType = 'Expire'
) AS LedgerSummary
GROUP BY ReportMonth, PointCategory
ORDER BY ReportMonth DESC, PointCategory;
GO