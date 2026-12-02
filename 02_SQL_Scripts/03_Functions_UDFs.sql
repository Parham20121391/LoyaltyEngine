USE LoyaltyEngineDB;
GO

-- ==========================================================
-- 1. تابع اسکالر محاسبه امتیاز خرید (fn_CalculatePurchasePoints)
-- ==========================================================
CREATE FUNCTION dbo.fn_CalculatePurchasePoints (
    @NetAmount DECIMAL(18, 0),
    @TierID TINYINT
)
RETURNS INT
AS
BEGIN
    DECLARE @Multiplier DECIMAL(4, 2);
    DECLARE @EarnedPoints INT;

    -- اگر مبلغ خرید صفر یا منفی بود، امتیاز صفر برگردان
    IF @NetAmount <= 0
        RETURN 0;

    -- خواندن ضریب امتیازدهی از جدول سطوح وفاداری
    SELECT @Multiplier = PointMultiplier
    FROM LoyaltyTiers
    WHERE TierID = @TierID;

    -- اگر سطح پیدا نشد، ضریب پیش‌فرض 1.00 در نظر گرفته شود
    SET @Multiplier = ISNULL(@Multiplier, 1.00);

    -- فرمول: (مبلغ خالص تقسیم بر 10000) ضربدر ضریب سطح و رند به پایین با FLOOR
    SET @EarnedPoints = CAST(FLOOR((@NetAmount / 10000.0) * @Multiplier) AS INT);

    RETURN @EarnedPoints;
END;
GO

-- ==========================================================
-- 2. تابع اسکالر ارزیابی ریسک ریزش مشتری (fn_EvaluateChurnStatus)
-- ==========================================================
CREATE FUNCTION dbo.fn_EvaluateChurnStatus (
    @MemberID INT
)
RETURNS VARCHAR(30)
AS
BEGIN
    DECLARE @LastPurchaseDate DATETIME2;
    DECLARE @DaysSinceLastPurchase INT;
    DECLARE @Status VARCHAR(30);

    -- پیدا کردن تاریخ آخرین خرید این عضو
    SELECT @LastPurchaseDate = MAX(PurchaseDate)
    FROM Purchases
    WHERE MemberID = @MemberID;

    -- اگر هیچ خریدی تا امروز نداشته باشد
    IF @LastPurchaseDate IS NULL
        RETURN 'Never Purchased';

    -- محاسبه تعداد روزهای گذشته از آخرین خرید
    SET @DaysSinceLastPurchase = DATEDIFF(DAY, @LastPurchaseDate, SYSDATETIME());

    -- دسته‌بندی وضعیت ریزش بر اساس تعداد روزهای بی‌خرید بودن
    SET @Status = CASE
        WHEN @DaysSinceLastPurchase <= 30 THEN 'Active'
        WHEN @DaysSinceLastPurchase <= 45 THEN 'Cooling Down'
        WHEN @DaysSinceLastPurchase <= 90 THEN 'High Churn Risk'
        ELSE 'Lost'
    END;

    RETURN @Status;
END;
GO

-- ==========================================================
-- 3. تابع جدولی کارنامه کامل عضو (fn_GetMemberDashboard)
-- ==========================================================
CREATE FUNCTION dbo.fn_GetMemberDashboard (
    @MobileNumber CHAR(11)
)
RETURNS TABLE
AS
RETURN
(
    SELECT
        m.MemberID,
        m.FullName,
        m.MobileNumber,
        lt.TierName AS CurrentTier,
        m.AvailablePoints,
        m.TotalLifetimePoints,
        (SELECT COUNT(*) FROM Purchases p WHERE p.MemberID = m.MemberID) AS TotalPurchasesCount,
        ISNULL((SELECT SUM(p.NetAmount) FROM Purchases p WHERE p.MemberID = m.MemberID), 0) AS TotalNetSpent,
        (SELECT MAX(p.PurchaseDate) FROM Purchases p WHERE p.MemberID = m.MemberID) AS LastPurchaseDate,
        dbo.fn_EvaluateChurnStatus(m.MemberID) AS ChurnStatus,
        (SELECT COUNT(*) FROM Members ref WHERE ref.ReferrerMemberID = m.MemberID) AS ReferredFriendsCount,
        (SELECT COUNT(*) FROM Coupons c WHERE c.MemberID = m.MemberID AND c.IsRedeemed = 0 AND c.ExpiresAt > SYSDATETIME()) AS ActiveCouponsCount
    FROM Members AS m
    INNER JOIN LoyaltyTiers AS lt ON m.CurrentTierID = lt.TierID
    WHERE m.MobileNumber = @MobileNumber
);
GO