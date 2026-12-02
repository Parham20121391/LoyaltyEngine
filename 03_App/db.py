import pyodbc

# تنظیمات اتصال به SQL Server
SERVER_NAME = "localhost"  # اگر با SQLEXPRESS وصل می‌شوی، این را بگذار r"localhost\SQLEXPRESS"
DATABASE_NAME = "LoyaltyEngineDB"


def get_odbc_driver():
    """بهترین درایور نصب‌شده SQL Server را به‌صورت خودکار پیدا می‌کند."""
    installed = pyodbc.drivers()
    preferred = [
        "ODBC Driver 18 for SQL Server",
        "ODBC Driver 17 for SQL Server",
        "SQL Server Native Client 11.0",
        "SQL Server",
    ]
    for driver in preferred:
        if driver in installed:
            return driver
    raise RuntimeError(f"هیچ درایور SQL Server یافت نشد! درایورهای موجود: {installed}")


def get_connection():
    """یک اتصال ایمن به دیتابیس LoyaltyEngineDB برقرار می‌کند."""
    driver = get_odbc_driver()
    conn_str = (
        f"DRIVER={{{driver}}};"
        f"SERVER={SERVER_NAME};"
        f"DATABASE={DATABASE_NAME};"
        "Trusted_Connection=yes;"
        "TrustServerCertificate=yes;"
    )
    return pyodbc.connect(conn_str)


# تست مستقیم اتصال (فقط وقتی خود این فایل را اجرا کنیم)
if __name__ == "__main__":
    try:
        conn = get_connection()
        cursor = conn.cursor()
        cursor.execute("SELECT COUNT(*) FROM Members;")
        count = cursor.fetchone()[0]
        print(f"✅ اتصال به دیتابیس LoyaltyEngineDB با موفقیت برقرار شد!")
        print(f"📊 تعداد اعضای ثبت‌شده در باشگاه: {count} نفر")
        conn.close()
    except Exception as e:
        print("❌ خطا در اتصال به دیتابیس:")
        print(e)