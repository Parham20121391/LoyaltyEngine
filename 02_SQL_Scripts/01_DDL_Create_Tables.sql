-- 1. ساخت دیتابیس پروژه
CREATE DATABASE LoyaltyEngineDB;
GO

-- 2. انتخاب دیتابیس جدید برای اجرای دستورات بعدی داخل آن
USE LoyaltyEngineDB;
GO

-- 3. ساخت جدول اول: سطوح وفاداری (برنزی، نقره‌ای، طلایی، VIP)
CREATE TABLE LoyaltyTiers (
    TierID TINYINT IDENTITY(1,1) PRIMARY KEY,
    TierName NVARCHAR(50) NOT NULL UNIQUE,
    MinLifetimePoints INT NOT NULL CHECK (MinLifetimePoints >= 0),
    PointMultiplier DECIMAL(4, 2) NOT NULL CHECK (PointMultiplier >= 1.00),
    PermanentDiscountPercent DECIMAL(5, 2) NOT NULL DEFAULT 0 CHECK (PermanentDiscountPercent >= 0 AND PermanentDiscountPercent <= 100)
);
GO

-- 4. ساخت جدول دوم: شعب فروشگاه
CREATE TABLE Branches (
    BranchID INT IDENTITY(1,1) PRIMARY KEY,
    BranchName NVARCHAR(100) NOT NULL,
    City NVARCHAR(50) NOT NULL,
    District NVARCHAR(50) NULL,
    IsActive BIT NOT NULL DEFAULT 1
);
GO

USE LoyaltyEngineDB;
GO

-- 5. ساخت جدول سوم: اعضای باشگاه مشتریان
CREATE TABLE Members (
    MemberID INT IDENTITY(1,1) PRIMARY KEY,
    FullName NVARCHAR(100) NOT NULL,
    MobileNumber CHAR(11) NOT NULL UNIQUE,
    BirthDate DATE NULL,
    City NVARCHAR(50) NOT NULL,
    District NVARCHAR(50) NULL,
    CurrentTierID TINYINT NOT NULL DEFAULT 1,
    ReferrerMemberID INT NULL,
    TotalLifetimePoints INT NOT NULL DEFAULT 0 CHECK (TotalLifetimePoints >= 0),
    AvailablePoints INT NOT NULL DEFAULT 0 CHECK (AvailablePoints >= 0),
    IsActive BIT NOT NULL DEFAULT 1,
    JoinDate DATETIME2 NOT NULL DEFAULT SYSDATETIME(),

    CONSTRAINT FK_Members_LoyaltyTiers FOREIGN KEY (CurrentTierID) REFERENCES LoyaltyTiers(TierID),
    CONSTRAINT FK_Members_Referrer FOREIGN KEY (ReferrerMemberID) REFERENCES Members(MemberID),
    CONSTRAINT CHK_Members_NoSelfReferral CHECK (ReferrerMemberID <> MemberID)
);
GO

-- 6. ساخت جدول چهارم: کاتالوگ جوایز
CREATE TABLE RewardCatalog (
    RewardID INT IDENTITY(1,1) PRIMARY KEY,
    RewardTitle NVARCHAR(150) NOT NULL,
    RequiredPoints INT NOT NULL CHECK (RequiredPoints > 0),
    DiscountType VARCHAR(10) NOT NULL CHECK (DiscountType IN ('Fixed', 'Percent')),
    DiscountValue DECIMAL(18, 0) NOT NULL CHECK (DiscountValue > 0),
    ValidDays INT NOT NULL CHECK (ValidDays > 0),
    IsActive BIT NOT NULL DEFAULT 1
);
GO

USE LoyaltyEngineDB;
GO

-- 7. ساخت جدول پنجم: کدهای تخفیف صادرشده (کوپن‌ها)
CREATE TABLE Coupons (
    CouponID INT IDENTITY(1,1) PRIMARY KEY,
    CouponCode VARCHAR(20) NOT NULL UNIQUE,
    MemberID INT NOT NULL,
    RewardID INT NOT NULL,
    IssuedAt DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    ExpiresAt DATETIME2 NOT NULL,
    IsRedeemed BIT NOT NULL DEFAULT 0,
    RedeemedAt DATETIME2 NULL,

    CONSTRAINT FK_Coupons_Members FOREIGN KEY (MemberID) REFERENCES Members(MemberID),
    CONSTRAINT FK_Coupons_RewardCatalog FOREIGN KEY (RewardID) REFERENCES RewardCatalog(RewardID),
    CONSTRAINT CHK_Coupons_ValidExpiry CHECK (ExpiresAt > IssuedAt)
);
GO

-- 8. ساخت جدول ششم: خریدها و فاکتورها
CREATE TABLE Purchases (
    PurchaseID BIGINT IDENTITY(1,1) PRIMARY KEY,
    MemberID INT NOT NULL,
    BranchID INT NOT NULL,
    GrossAmount DECIMAL(18, 0) NOT NULL CHECK (GrossAmount > 0),
    DiscountAmount DECIMAL(18, 0) NOT NULL DEFAULT 0 CHECK (DiscountAmount >= 0),
    NetAmount DECIMAL(18, 0) NOT NULL CHECK (NetAmount >= 0),
    CouponID INT NULL,
    PurchaseDate DATETIME2 NOT NULL DEFAULT SYSDATETIME(),

    CONSTRAINT FK_Purchases_Members FOREIGN KEY (MemberID) REFERENCES Members(MemberID),
    CONSTRAINT FK_Purchases_Branches FOREIGN KEY (BranchID) REFERENCES Branches(BranchID),
    CONSTRAINT FK_Purchases_Coupons FOREIGN KEY (CouponID) REFERENCES Coupons(CouponID),
    CONSTRAINT CHK_Purchases_DiscountNotExceedGross CHECK (DiscountAmount <= GrossAmount),
    CONSTRAINT CHK_Purchases_NetAmountCalc CHECK (NetAmount = GrossAmount - DiscountAmount)
);
GO

-- 9. ساخت جدول هفتم: دفتر کل امتیازها (PointLedger)
CREATE TABLE PointLedger (
    LedgerID BIGINT IDENTITY(1,1) PRIMARY KEY,
    MemberID INT NOT NULL,
    PurchaseID BIGINT NULL,
    EventType VARCHAR(20) NOT NULL CHECK (EventType IN ('EarnPurchase', 'EarnReferral', 'BirthdayBonus', 'Redeem', 'Expire')),
    PointsDelta INT NOT NULL CHECK (PointsDelta <> 0),
    RemainingPoints INT NOT NULL DEFAULT 0 CHECK (RemainingPoints >= 0),
    ExpiresAt DATE NULL,
    CreatedAt DATETIME2 NOT NULL DEFAULT SYSDATETIME(),

    CONSTRAINT FK_PointLedger_Members FOREIGN KEY (MemberID) REFERENCES Members(MemberID),
    CONSTRAINT FK_PointLedger_Purchases FOREIGN KEY (PurchaseID) REFERENCES Purchases(PurchaseID)
);
GO

USE LoyaltyEngineDB;
GO

-- 10. ساخت جدول هشتم: صف ارسال پیامک خودکار
CREATE TABLE SMSOutboxQueue (
    SMSID BIGINT IDENTITY(1,1) PRIMARY KEY,
    MemberID INT NOT NULL,
    MobileNumber CHAR(11) NOT NULL,
    MessageType VARCHAR(20) NOT NULL CHECK (MessageType IN ('Welcome', 'ReferralBonus', 'TierUpgrade', 'ChurnWinBack', 'ExpiryWarning')),
    MessageBody NVARCHAR(500) NOT NULL,
    SendStatus VARCHAR(15) NOT NULL DEFAULT 'Pending' CHECK (SendStatus IN ('Pending', 'Sent', 'Failed')),
    CreatedAt DATETIME2 NOT NULL DEFAULT SYSDATETIME(),

    CONSTRAINT FK_SMSOutboxQueue_Members FOREIGN KEY (MemberID) REFERENCES Members(MemberID)
);
GO

-- 11. ساخت جدول نهم: تاریخچه ارتقای سطح وفاداری
CREATE TABLE TierUpgradeLogs (
    LogID INT IDENTITY(1,1) PRIMARY KEY,
    MemberID INT NOT NULL,
    OldTierID TINYINT NOT NULL,
    NewTierID TINYINT NOT NULL,
    UpgradedAt DATETIME2 NOT NULL DEFAULT SYSDATETIME(),

    CONSTRAINT FK_TierUpgradeLogs_Members FOREIGN KEY (MemberID) REFERENCES Members(MemberID),
    CONSTRAINT FK_TierUpgradeLogs_OldTier FOREIGN KEY (OldTierID) REFERENCES LoyaltyTiers(TierID),
    CONSTRAINT FK_TierUpgradeLogs_NewTier FOREIGN KEY (NewTierID) REFERENCES LoyaltyTiers(TierID),
    CONSTRAINT CHK_TierUpgradeLogs_DifferentTiers CHECK (NewTierID <> OldTierID)
);
GO