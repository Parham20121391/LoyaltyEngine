import sys
import pyodbc
from db import get_connection
import builtins
import arabic_reshaper
from bidi.algorithm import get_display


def _fix_fa(text):
    return "\n".join(
        get_display(arabic_reshaper.reshape(line))
        for line in str(text).split("\n")
    )


_orig_print = builtins.print
_orig_input = builtins.input


def print(*args, **kwargs):
    _orig_print(*(_fix_fa(a) for a in args), **kwargs)


def input(prompt=""):
    return _orig_input(_fix_fa(prompt))
# تنظیم خروجی ترمینال ویندوز برای نمایش بدون خطای متن فارسی
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")


def clean_sql_error(err: Exception) -> str:
    """پیام خطای فارسیِ ارسالی از THROW دیتابیس را تمیز استخراج می‌کند."""
    text = str(err)
    if "[SQL Server]" in text:
        text = text.split("[SQL Server]")[-1]
        if "(" in text:
            text = text.rsplit("(", 1)[0]
    return text.strip()


# ==========================================================
# ماژول ۱: ثبت‌نام سریع و مشاهده درخت شبکه معرفی دوستان
# ==========================================================
def module_register_and_referrals():
    print("\n--- ۱. ثبت‌نام سریع و شبکه معرفی ---")
    print("1) ثبت‌نام عضو جدید (با امکان معرفی دوست)")
    print("2) مشاهده درخت شبکه معرفی دوستان")
    sub = input("انتخاب شما: ").strip()

    conn = get_connection()
    cursor = conn.cursor()
    try:
        if sub == "1":
            full_name = input("نام و نام خانوادگی: ").strip()
            mobile = input("شماره موبایل (۱۱ رقم): ").strip()
            birth_date = input("تاریخ تولد (مثلاً 1995-05-10 یا Enter برای خالی): ").strip() or None
            city = input("شهر: ").strip()
            district = input("منطقه (یا Enter برای خالی): ").strip() or None
            ref_mobile = input("شماره موبایل معرف (اختیاری - Enter برای بدون معرف): ").strip() or None

            # فراخوانی ایمن و پارامتریک رویه ذخیره‌شده
            cursor.execute(
                "EXEC dbo.sp_RegisterMemberWithReferral ?, ?, ?, ?, ?, ?",
                (full_name, mobile, birth_date, city, district, ref_mobile),
            )
            row = cursor.fetchone()
            conn.commit()
            print(f"\n✅ عضو جدید با شناسه {row.NewMemberID} ({row.FullName}) ثبت شد!")
            if row.ReferrerID:
                print("🎁 ۱۰۰ امتیاز هدیه معرفی + پیامک تبریک برای معرف ثبت شد.")

        elif sub == "2":
            cursor.execute("SELECT MemberID, MemberName, MemberMobile, City, ReferrerName FROM dbo.vw_ReferralNetworkTree;")
            rows = cursor.fetchall()
            print("\n📋 درخت شبکه معرفی دوستان:")
            for r in rows:
                print(f"  [{r.MemberID}] {r.MemberName} ({r.MemberMobile}) - {r.City}  <-- معرف: {r.ReferrerName}")
    except pyodbc.Error as e:
        conn.rollback()
        print(f"\n❌ خطا از سمت دیتابیس: {clean_sql_error(e)}")
    finally:
        conn.close()


# ==========================================================
# ماژول ۲: میز صندوقدار (POS) - استعلام با موبایل و ثبت خرید
# ==========================================================
def module_pos_cashier():
    print("\n--- ۲. میز صندوقدار (POS) ---")
    mobile = input("شماره موبایل ۱۱ رقمی مشتری را وارد کنید: ").strip()

    conn = get_connection()
    cursor = conn.cursor()
    try:
        # استعلام پارامتریک (ایمن در برابر SQL Injection)
        cursor.execute("SELECT * FROM dbo.fn_GetMemberDashboard(?);", (mobile,))
        member = cursor.fetchone()

        if not member:
            print("❌ عضوی با این شماره موبایل یافت نشد.")
            return

        print("\n🧾 کارنامه آنی مشتری:")
        print(f"  نام: {member.FullName} | سطح: {member.CurrentTier}")
        print(f"  امتیاز قابل مصرف: {member.AvailablePoints} | امتیاز کل: {member.TotalLifetimePoints}")
        print(f"  مجموع خرید: {member.TotalNetSpent:,.0f} تومان | وضعیت ریزش: {member.ChurnStatus}")

        # نمایش کدهای تخفیف فعال مشتری
        cursor.execute(
            "SELECT CouponCode, RewardTitle, DaysUntilExpiry FROM dbo.vw_ActiveMemberCoupons WHERE MobileNumber = ?;",
            (mobile,),
        )
        coupons = cursor.fetchall()
        if coupons:
            print("  🎟️ کدهای تخفیف فعال:")
            for c in coupons:
                print(f"     - {c.CouponCode} ({c.RewardTitle}) | اعتبار: {c.DaysUntilExpiry} روز")
        else:
            print("  🎟️ کد تخفیف فعالی ندارد.")

        # سوال برای ثبت خرید جدید
        buy = input("\nآیا می‌خواهید برای این مشتری خرید ثبت کنید؟ (y/n): ").strip().lower()
        if buy != "y":
            return

        cursor.execute("SELECT BranchID, BranchName, City FROM Branches WHERE IsActive = 1;")
        print("\nشعب فعال:")
        for b in cursor.fetchall():
            print(f"  {b.BranchID}) {b.BranchName} ({b.City})")

        branch_id = int(input("شناسه شعبه: ").strip())
        gross_amount = int(input("مبلغ کل فاکتور (تومان): ").strip())
        coupon_code = input("کد تخفیف (اختیاری - Enter برای بدون کد): ").strip() or None

        cursor.execute(
            "EXEC dbo.sp_RecordPurchaseAndAwardPoints ?, ?, ?, ?",
            (mobile, branch_id, gross_amount, coupon_code),
        )
        receipt = cursor.fetchone()
        conn.commit()

        print("\n✅ خرید با موفقیت ثبت شد! رسید فاکتور:")
        print(f"  شماره فاکتور: {receipt.PurchaseID}")
        print(f"  مبلغ ناخالص: {receipt.GrossAmount:,.0f} | تخفیف: {receipt.DiscountAmount:,.0f} | پرداختی: {receipt.NetAmount:,.0f} تومان")
        print(f"  ⭐ امتیاز جدید کسب‌شده: {receipt.EarnedPoints}")

        # بررسی سطح جدید (در صورت ارتقای خودکار توسط تریگر)
        cursor.execute("SELECT CurrentTier, AvailablePoints FROM dbo.fn_GetMemberDashboard(?);", (mobile,))
        updated = cursor.fetchone()
        print(f"  🏆 وضعیت جدید: سطح {updated.CurrentTier} | امتیاز قابل مصرف: {updated.AvailablePoints}")

    except ValueError:
        print("❌ لطفاً برای شناسه شعبه و مبلغ، فقط عدد صحیح وارد کنید.")
    except pyodbc.Error as e:
        conn.rollback()
        print(f"\n❌ عملیات رد شد: {clean_sql_error(e)}")
    finally:
        conn.close()


# ==========================================================
# ماژول ۳: فروشگاه جوایز و صدور کد تخفیف یک‌بارمصرف
# ==========================================================
def module_reward_store():
    print("\n--- ۳. فروشگاه جوایز و صدور کوپن ---")
    mobile = input("شماره موبایل مشتری: ").strip()

    conn = get_connection()
    cursor = conn.cursor()
    try:
        cursor.execute("SELECT MemberID, FullName, AvailablePoints FROM Members WHERE MobileNumber = ? AND IsActive = 1;", (mobile,))
        member = cursor.fetchone()
        if not member:
            print("❌ عضوی با این شماره موبایل یافت نشد.")
            return

        print(f"\n👤 {member.FullName} | امتیاز قابل مصرف فعلی: {member.AvailablePoints}")

        cursor.execute("SELECT RewardID, RewardTitle, RequiredPoints, ValidDays FROM RewardCatalog WHERE IsActive = 1 ORDER BY RequiredPoints;")
        print("\n🎁 لیست جوایز باشگاه:")
        for r in cursor.fetchall():
            status = "✅ قابل دریافت" if member.AvailablePoints >= r.RequiredPoints else "🔒 امتیاز ناکافی"
            print(f"  {r.RewardID}) {r.RewardTitle} | امتیاز لازم: {r.RequiredPoints} | اعتبار: {r.ValidDays} روز [{status}]")

        reward_id = int(input("\nشناسه جایزه انتخابی (0 برای انصراف): ").strip())
        if reward_id == 0:
            return

        cursor.execute("EXEC dbo.sp_RedeemPointsForCoupon ?, ?", (member.MemberID, reward_id))
        res = cursor.fetchone()
        conn.commit()

        print("\n🎉 کد تخفیف با موفقیت صادر شد:")
        print(f"  کد کوپن: {res.CouponCode}")
        print(f"  جایزه: {res.RewardTitle} | امتیاز کسرشده: {res.PointsSpent}")
        print(f"  امتیاز باقی‌مانده: {res.RemainingAvailablePoints} | انقضا: {str(res.ExpiresAt)[:10]}")

    except ValueError:
        print("❌ لطفاً شناسه جایزه را به صورت عدد وارد کنید.")
    except pyodbc.Error as e:
        conn.rollback()
        print(f"\n❌ خطا: {clean_sql_error(e)}")
    finally:
        conn.close()


# ==========================================================
# ماژول ۴: عملیات دوره‌ای، انقضای امتیاز و مدیریت صف پیامک
# ==========================================================
def module_operations_and_sms():
    print("\n--- ۴. مدیریت عملیات دوره‌ای و صف پیامک ---")
    print("1) اجرای دستی انقضای امتیازهای تاریخ‌گذشته")
    print("2) مشاهده آخرین پیامک‌های صف SMSOutboxQueue")
    print("3) اجرای کمپین پیامک بازگشت برای مشتریان در آستانه ریزش")
    sub = input("انتخاب شما: ").strip()

    conn = get_connection()
    cursor = conn.cursor()
    try:
        if sub == "1":
            cursor.execute("EXEC dbo.sp_ExpireOutdatedPoints;")
            res = cursor.fetchone()
            conn.commit()
            print(f"\n✅ عملیات انقضا انجام شد: {res.ProcessedRowsCount} ردیف پردازش و مجموعاً {res.TotalExpiredPoints} امتیاز منقضی شد.")

        elif sub == "2":
            cursor.execute("SELECT TOP 15 SMSID, MobileNumber, MessageType, SendStatus, MessageBody FROM SMSOutboxQueue ORDER BY SMSID DESC;")
            print("\n📩 آخرین پیامک‌های صف ارسال:")
            for s in cursor.fetchall():
                print(f"  [{s.SMSID}] {s.MobileNumber} | {s.MessageType} | وضعیت: {s.SendStatus}")
                print(f"      متن: {s.MessageBody}")

        elif sub == "3":
            cursor.execute("SELECT MemberID, FullName, MobileNumber, DaysInactive, CampaignPriority FROM dbo.vw_ChurnWinBackTargets;")
            targets = cursor.fetchall()
            if not targets:
                print("✅ در حال حاضر هیچ مشتری در آستانه ریزش وجود ندارد.")
                return

            print("\n⚠️ مشتریان در آستانه ریزش (بیش از ۴۵ روز بدون خرید):")
            for t in targets:
                print(f"  - {t.FullName} ({t.MobileNumber}) | {t.DaysInactive} روز بی‌خرید | اولویت: {t.CampaignPriority}")

            confirm = input("\nآیا پیامک بازگشت برای این افراد در صف پیامک ثبت شود؟ (y/n): ").strip().lower()
            if confirm == "y":
                for t in targets:
                    msg = f"{t.FullName} عزیز، دلتنگتان هستیم! با مراجعه بعدی از هدیه بازگشت ({t.CampaignPriority}) بهره‌مند شوید."
                    cursor.execute(
                        "INSERT INTO SMSOutboxQueue (MemberID, MobileNumber, MessageType, MessageBody, SendStatus) VALUES (?, ?, 'ChurnWinBack', ?, 'Pending');",
                        (t.MemberID, t.MobileNumber, msg),
                    )
                conn.commit()
                print(f"\n✅ {len(targets)} پیامک کمپین بازگشت با موفقیت در صف ارسال قرار گرفت!")

    except pyodbc.Error as e:
        conn.rollback()
        print(f"\n❌ خطا: {clean_sql_error(e)}")
    finally:
        conn.close()


# ==========================================================
# ماژول ۵: داشبورد تحلیلی مدیر بازاریابی
# ==========================================================
def module_marketing_dashboard():
    print("\n--- ۵. داشبورد تحلیلی مدیر بازاریابی ---")
    conn = get_connection()
    cursor = conn.cursor()
    try:
        # ۱. مشتریان VIP هر شهر
        print("\n🏆 ۱) رتبه‌بندی ۳ مشتری برتر هر شهر (Whales):")
        cursor.execute("""
            WITH MemberSpending AS (
                SELECT m.FullName, m.City, lt.TierName, SUM(p.NetAmount) AS TotalNetSpent
                FROM Members m
                INNER JOIN LoyaltyTiers lt ON m.CurrentTierID = lt.TierID
                INNER JOIN Purchases p ON m.MemberID = p.MemberID
                GROUP BY m.MemberID, m.FullName, m.City, lt.TierName
            ),
            Ranked AS (
                SELECT City, DENSE_RANK() OVER (PARTITION BY City ORDER BY TotalNetSpent DESC) AS CityRank,
                       FullName, TierName, TotalNetSpent
                FROM MemberSpending
            )
            SELECT City, CityRank, FullName, TierName, TotalNetSpent
            FROM Ranked WHERE CityRank <= 3 ORDER BY City, CityRank;
        """)
        for r in cursor.fetchall():
            print(f"  [{r.City} - رتبه {r.CityRank}] {r.FullName} ({r.TierName}) | خرید کل: {r.TotalNetSpent:,.0f} تومان")

        # ۲. سفیران برند
        print("\n📣 ۲) سفیران برند (حداقل ۳ معرفی فعال):")
        cursor.execute("""
            SELECT ref.FullName, ref.MobileNumber, COUNT(m.MemberID) AS ActiveReferred
            FROM Members ref
            INNER JOIN Members m ON m.ReferrerMemberID = ref.MemberID
            WHERE EXISTS (SELECT 1 FROM Purchases p WHERE p.MemberID = m.MemberID)
            GROUP BY ref.MemberID, ref.FullName, ref.MobileNumber
            HAVING COUNT(m.MemberID) >= 3
            ORDER BY ActiveReferred DESC;
        """)
        for r in cursor.fetchall():
            print(f"  - {r.FullName} ({r.MobileNumber}) | تعداد معرفی‌های خریدار: {r.ActiveReferred} نفر")

        # ۳. افت رفتاری (Behavioral Churn)
        print("\n📉 ۳) مشتریان دارای افت خرید در ۳۰ روز اخیر (Behavioral Churn):")
        cursor.execute("""
            WITH Last30Days AS (
                SELECT MemberID, SUM(NetAmount) AS RecentSpent
                FROM Purchases WHERE DATEDIFF(DAY, PurchaseDate, SYSDATETIME()) <= 30
                GROUP BY MemberID
            )
            SELECT m.FullName, m.MobileNumber, l.RecentSpent
            FROM Members m
            INNER JOIN Last30Days l ON m.MemberID = l.MemberID
            WHERE EXISTS (
                SELECT 1 FROM Purchases ph WHERE ph.MemberID = m.MemberID
                  AND DATEDIFF(DAY, ph.PurchaseDate, SYSDATETIME()) BETWEEN 31 AND 120
            )
            AND l.RecentSpent < ALL (
                SELECT SUM(pp.NetAmount) FROM Purchases pp
                WHERE pp.MemberID = m.MemberID
                  AND DATEDIFF(DAY, pp.PurchaseDate, SYSDATETIME()) BETWEEN 31 AND 120
                GROUP BY (DATEDIFF(DAY, pp.PurchaseDate, SYSDATETIME()) - 1) / 30
            )
            AND NOT EXISTS (
                SELECT 1 FROM Coupons c WHERE c.MemberID = m.MemberID
                  AND c.IsRedeemed = 0 AND c.ExpiresAt > SYSDATETIME()
            );
        """)
        churns = cursor.fetchall()
        for r in churns:
            print(f"  - {r.FullName} ({r.MobileNumber}) | خرید ۳۰ روز اخیر: {r.RecentSpent:,.0f} تومان")

        # ۴. تراز ماهانه امتیازها
        print("\n⚖️ ۴) تراز ماهانه امتیازهای صادرشده در برابر مصرف و انقضا:")
        cursor.execute("""
            SELECT ReportMonth, PointCategory, SUM(TotalPoints) AS TotalPoints
            FROM (
                SELECT FORMAT(CreatedAt, 'yyyy-MM') AS ReportMonth, N'صادرشده' AS PointCategory, PointsDelta AS TotalPoints
                FROM PointLedger WHERE PointsDelta > 0
                UNION ALL
                SELECT FORMAT(CreatedAt, 'yyyy-MM'), N'مصرف‌شده', ABS(PointsDelta)
                FROM PointLedger WHERE EventType = 'Redeem'
                UNION ALL
                SELECT FORMAT(CreatedAt, 'yyyy-MM'), N'منقضی‌شده', ABS(PointsDelta)
                FROM PointLedger WHERE EventType = 'Expire'
            ) AS T
            GROUP BY ReportMonth, PointCategory
            ORDER BY ReportMonth DESC, PointCategory;
        """)
        for r in cursor.fetchall():
            print(f"  ماه {r.ReportMonth} | {r.PointCategory}: {r.TotalPoints} امتیاز")

    except pyodbc.Error as e:
        print(f"\n❌ خطا در دریافت گزارش: {clean_sql_error(e)}")
    finally:
        conn.close()


# ==========================================================
# منوی اصلی برنامه
# ==========================================================
def main():
    while True:
        print("\n==============================================")
        print("   🌟 موتور هوشمند وفاداری مشتریان (POS/CRM)   ")
        print("==============================================")
        print("1) ثبت‌نام سریع و شبکه معرفی دوستان")
        print("2) میز صندوقدار (استعلام موبایل، خرید و کوپن)")
        print("3) فروشگاه جوایز و صدور کد تخفیف")
        print("4) مدیریت عملیات دوره‌ای و صف پیامک")
        print("5) داشبورد تحلیلی مدیر بازاریابی")
        print("0) خروج")

        choice = input("\nشماره بخش مورد نظر را وارد کنید: ").strip()
        if choice == "1":
            module_register_and_referrals()
        elif choice == "2":
            module_pos_cashier()
        elif choice == "3":
            module_reward_store()
        elif choice == "4":
            module_operations_and_sms()
        elif choice == "5":
            module_marketing_dashboard()
        elif choice == "0":
            print("خروج از سیستم. موفق باشید!")
            break
        else:
            print("❌ گزینه نامعتبر است، دوباره تلاش کنید.")


if __name__ == "__main__":
    main()