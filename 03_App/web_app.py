import json
from flask import Flask, request, redirect, url_for, flash, render_template_string, jsonify
import pyodbc
from db import get_connection

app = Flask(__name__, static_folder="static")
app.secret_key = "loyalty-engine-studio-pro-key"


def clean_sql_error(err: Exception) -> str:
    """Extracts the clean error message thrown by SQL Server."""
    text = str(err)
    if "[SQL Server]" in text:
        text = text.split("[SQL Server]")[-1]
        if "(" in text:
            text = text.rsplit("(", 1)[0]
    return text.strip()


def get_global_kpis(cursor):
    """Fetches live KPI metrics for the animated top cards."""
    cursor.execute("SELECT COUNT(*) FROM Members WHERE IsActive = 1;")
    total_members = int(cursor.fetchone()[0] or 0)

    cursor.execute("SELECT ISNULL(SUM(NetAmount), 0) FROM Purchases;")
    total_sales = int(cursor.fetchone()[0] or 0)

    cursor.execute("SELECT COUNT(*) FROM dbo.vw_ActiveMemberCoupons;")
    active_coupons = int(cursor.fetchone()[0] or 0)

    cursor.execute("SELECT COUNT(*) FROM dbo.vw_ChurnWinBackTargets;")
    churn_risk = int(cursor.fetchone()[0] or 0)

    return {
        "total_members": total_members,
        "total_sales": total_sales,
        "active_coupons": active_coupons,
        "churn_risk": churn_risk,
    }


# ==========================================================
# Master Studio Layout (Links to static/studio.css & motion.js)
# ==========================================================
BASE_HTML = """
<!DOCTYPE html>
<html lang="en" dir="ltr">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>LoyaltyEngine — Smart Loyalty & Churn CRM</title>
    <link rel="stylesheet" href="{{ url_for('static', filename='studio.css') }}">
    <script src="https://cdn.jsdelivr.net/npm/chart.js@4.4.3/dist/chart.umd.min.js"></script>
</head>
<body>
    <div id="page-progress" class="page-progress"></div>
    <canvas id="confetti-canvas"></canvas>

    <div class="bg-orbs">
        <div class="orb orb-1"></div>
        <div class="orb orb-2"></div>
        <div class="orb orb-3"></div>
    </div>
    <div class="bg-grid"></div>

    <!-- Left Sidebar -->
    <aside class="sidebar">
        <div class="brand">
            <div class="brand-logo">LE</div>
            <div class="brand-text">
                <h1>LoyaltyEngine</h1>
                <span>Smart Loyalty & Churn CRM</span>
            </div>
        </div>

        <div id="cmd-trigger" class="cmd-trigger">
            <span>Quick Command...</span>
            <span class="kbd">Ctrl K</span>
        </div>

        <div class="nav-label">Workspace</div>
        <nav class="nav-links">
            <a href="{{ url_for('dashboard') }}" class="{{ 'active' if page=='dashboard' else '' }}">
                <span class="nav-left">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor"><rect x="3" y="3" width="7" height="9" rx="2"/><rect x="14" y="3" width="7" height="5" rx="2"/><rect x="14" y="12" width="7" height="9" rx="2"/><rect x="3" y="16" width="7" height="5" rx="2"/></svg>
                    Analytics Dashboard
                </span>
            </a>
            <a href="{{ url_for('pos') }}" class="{{ 'active' if page=='pos' else '' }}">
                <span class="nav-left">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor"><rect x="2" y="5" width="20" height="14" rx="3"/><line x1="2" y1="10" x2="22" y2="10"/></svg>
                    Cashier POS
                </span>
            </a>
            <a href="{{ url_for('register') }}" class="{{ 'active' if page=='register' else '' }}">
                <span class="nav-left">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor"><path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/></svg>
                    Members & Referrals
                </span>
            </a>
            <a href="{{ url_for('rewards') }}" class="{{ 'active' if page=='rewards' else '' }}">
                <span class="nav-left">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor"><polyline points="20 12 20 22 4 22 4 12"/><rect x="2" y="7" width="20" height="5"/><line x1="12" y1="22" x2="12" y2="7"/><path d="M12 7H7.5a2.5 2.5 0 0 1 0-5C11 2 12 7 12 7z"/><path d="M12 7h4.5a2.5 2.5 0 0 0 0-5C13 2 12 7 12 7z"/></svg>
                    Reward Store
                </span>
            </a>
            <a href="{{ url_for('operations') }}" class="{{ 'active' if page=='operations' else '' }}">
                <span class="nav-left">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor"><path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/></svg>
                    SMS Queue & Ops
                </span>
            </a>
        </nav>

        <div class="nav-label" style="margin-top:14px;">Security & QA</div>
        <nav class="nav-links">
            <a href="{{ url_for('defense_lab') }}" class="{{ 'active' if page=='defense' else '' }}">
                <span class="nav-left">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/></svg>
                    Defense Lab
                </span>
                <span class="nav-badge">8 Tests</span>
            </a>
        </nav>

        <div class="sidebar-footer">
            <div><span class="live-dot"></span><b>SQL Server Live</b></div>
            <div style="margin-top:4px; color:var(--muted);">LoyaltyEngineDB • Parameterized & SQLi-Safe</div>
        </div>
    </aside>

    <!-- Main Area -->
    <div class="main-wrap">
        <header class="topbar">
            <div class="page-title-wrap">
                <h2>{{ title }}</h2>
                <span>{{ subtitle }}</span>
            </div>
            <div class="topbar-actions">
                <form action="{{ url_for('pos') }}" method="get" class="quick-search">
                    <input type="text" name="mobile" placeholder="Quick lookup (09121000001)..." required>
                    <button type="submit">Lookup</button>
                </form>
                <button id="theme-toggle" class="icon-btn" type="button" title="Toggle Dark / Light Mode"></button>
            </div>
        </header>

        <main class="content">
            {% with messages = get_flashed_messages(with_categories=true) %}
                {% for cat, msg in messages %}
                    <div class="alert {{ cat }}" data-flash="{{ cat }}">
                        <span>{{ msg }}</span>
                        <span class="alert-close" onclick="this.parentElement.remove()">×</span>
                    </div>
                {% endfor %}
            {% endwith %}

            {{ content | safe }}
        </main>
    </div>

    <!-- Member 360° Slide-Over Drawer -->
    <div id="member-drawer" class="drawer-backdrop">
        <div class="drawer-panel">
            <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:18px; padding-bottom:12px; border-bottom:1px solid var(--border);">
                <h2 style="margin:0; font-size:17px;">Member 360° Profile</h2>
                <button id="drawer-close" class="icon-btn" type="button">×</button>
            </div>
            <div id="drawer-content"></div>
        </div>
    </div>

    <!-- Command Palette Modal (Ctrl + K) -->
    <div id="cmd-backdrop" class="cmd-backdrop">
        <div class="cmd-modal">
            <div class="cmd-input-wrap">
                <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="var(--primary)" stroke-width="2.2"><circle cx="11" cy="11" r="8"/><line x1="21" y1="21" x2="16.65" y2="16.65"/></svg>
                <input id="cmd-input" type="text" placeholder="Type a command or jump to a page...">
                <span class="kbd">ESC</span>
            </div>
            <div class="cmd-list">
                <a class="cmd-item" href="{{ url_for('dashboard') }}"><span>Analytics Dashboard</span><span class="badge indigo">View</span></a>
                <a class="cmd-item" href="{{ url_for('pos') }}"><span>Cashier POS Checkout</span><span class="badge indigo">POS</span></a>
                <a class="cmd-item" href="{{ url_for('pos', mobile='09121000001') }}"><span>Lookup Ali Rezaei (VIP)</span><span class="badge mint">09121000001</span></a>
                <a class="cmd-item" href="{{ url_for('pos', mobile='09121000018') }}"><span>Lookup Arash Yousefi (Near Silver Upgrade)</span><span class="badge amber">09121000018</span></a>
                <a class="cmd-item" href="{{ url_for('register') }}"><span>Register New Member & Referral Tree</span><span class="badge indigo">CRM</span></a>
                <a class="cmd-item" href="{{ url_for('rewards') }}"><span>Reward Store & Coupon Issuance</span><span class="badge indigo">Rewards</span></a>
                <a class="cmd-item" href="{{ url_for('operations') }}"><span>SMS Outbox Queue & Churn Campaigns</span><span class="badge indigo">Ops</span></a>
                <a class="cmd-item" href="{{ url_for('defense_lab') }}"><span>Open SQL Defense Lab (8 Edge-Case Tests)</span><span class="badge red">QA</span></a>
            </div>
        </div>
    </div>

    <script src="{{ url_for('static', filename='motion.js') }}"></script>
</body>
</html>
"""


def render_page(page_name, title, subtitle, inner_template, **context):
    content = render_template_string(inner_template, **context)
    return render_template_string(BASE_HTML, page=page_name, title=title, subtitle=subtitle, content=content)


# ==========================================================
# 1. Analytics Dashboard
# ==========================================================
@app.route("/")
@app.route("/dashboard")
def dashboard():
    conn = get_connection()
    cursor = conn.cursor()
    try:
        kpis = get_global_kpis(cursor)

        cursor.execute("""
            SELECT FORMAT(PurchaseDate, 'yyyy-MM') AS SalesMonth,
                   CAST(SUM(NetAmount) AS BIGINT) AS MonthlySales
            FROM Purchases
            GROUP BY FORMAT(PurchaseDate, 'yyyy-MM')
            ORDER BY SalesMonth ASC;
        """)
        monthly_rows = cursor.fetchall()
        sales_labels = [r.SalesMonth for r in monthly_rows]
        sales_values = [int(r.MonthlySales) for r in monthly_rows]

        cursor.execute("""
            SELECT lt.TierName, COUNT(m.MemberID) AS MemberCount
            FROM LoyaltyTiers lt
            LEFT JOIN Members m ON lt.TierID = m.CurrentTierID AND m.IsActive = 1
            GROUP BY lt.TierID, lt.TierName
            ORDER BY lt.TierID;
        """)
        tier_rows = cursor.fetchall()
        tier_labels = [r.TierName for r in tier_rows]
        tier_values = [int(r.MemberCount) for r in tier_rows]

        cursor.execute("""
            WITH MemberSpending AS (
                SELECT m.FullName, m.MobileNumber, m.City, lt.TierName, SUM(p.NetAmount) AS TotalNetSpent
                FROM Members m
                INNER JOIN LoyaltyTiers lt ON m.CurrentTierID = lt.TierID
                INNER JOIN Purchases p ON m.MemberID = p.MemberID
                GROUP BY m.MemberID, m.FullName, m.MobileNumber, m.City, lt.TierName
            ),
            Ranked AS (
                SELECT City, DENSE_RANK() OVER (PARTITION BY City ORDER BY TotalNetSpent DESC) AS CityRank,
                       FullName, MobileNumber, TierName, TotalNetSpent
                FROM MemberSpending
            )
            SELECT City, CityRank, FullName, MobileNumber, TierName, TotalNetSpent
            FROM Ranked WHERE CityRank <= 3 ORDER BY City, CityRank;
        """)
        whales = cursor.fetchall()
        max_spent = max((w.TotalNetSpent for w in whales), default=1) or 1

        cursor.execute("""
            SELECT ref.FullName, ref.MobileNumber, COUNT(m.MemberID) AS ActiveReferred
            FROM Members ref
            INNER JOIN Members m ON m.ReferrerMemberID = ref.MemberID
            WHERE EXISTS (SELECT 1 FROM Purchases p WHERE p.MemberID = m.MemberID)
            GROUP BY ref.MemberID, ref.FullName, ref.MobileNumber
            HAVING COUNT(m.MemberID) >= 3
            ORDER BY ActiveReferred DESC;
        """)
        advocates = cursor.fetchall()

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

        cursor.execute("""
            SELECT ReportMonth, PointCategory, SUM(TotalPoints) AS TotalPoints
            FROM (
                SELECT FORMAT(CreatedAt, 'yyyy-MM') AS ReportMonth, 'Issued (Liability)' AS PointCategory, PointsDelta AS TotalPoints
                FROM PointLedger WHERE PointsDelta > 0
                UNION ALL
                SELECT FORMAT(CreatedAt, 'yyyy-MM'), 'Redeemed (Coupons)', ABS(PointsDelta)
                FROM PointLedger WHERE EventType = 'Redeem'
                UNION ALL
                SELECT FORMAT(CreatedAt, 'yyyy-MM'), 'Expired', ABS(PointsDelta)
                FROM PointLedger WHERE EventType = 'Expire'
            ) AS T
            GROUP BY ReportMonth, PointCategory
            ORDER BY ReportMonth DESC, PointCategory;
        """)
        balance = cursor.fetchall()
    finally:
        conn.close()

    inner = """
    <div class="kpi-grid">
        <div class="kpi-card indigo spotlight-card anim d-1">
            <div>
                <div class="kpi-label">Total Net Revenue</div>
                <div class="kpi-val count-up" data-target="{{ kpis.total_sales }}" data-suffix=" T">0</div>
                <div class="kpi-trend">Live SQL Aggregation</div>
            </div>
            <div class="kpi-icon">
                <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><path d="M12 2v20M17 5H9.5a3.5 3.5 0 0 0 0 7h5a3.5 3.5 0 0 1 0 7H6"/></svg>
            </div>
        </div>
        <div class="kpi-card lavender spotlight-card anim d-2">
            <div>
                <div class="kpi-label">Active Club Members</div>
                <div class="kpi-val count-up" data-target="{{ kpis.total_members }}">0</div>
                <div class="kpi-trend">4 Loyalty Tiers</div>
            </div>
            <div class="kpi-icon">
                <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M23 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/></svg>
            </div>
        </div>
        <div class="kpi-card mint spotlight-card anim d-3">
            <div>
                <div class="kpi-label">Active Coupons</div>
                <div class="kpi-val count-up" data-target="{{ kpis.active_coupons }}">0</div>
                <div class="kpi-trend">Ready for POS</div>
            </div>
            <div class="kpi-icon">
                <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><path d="M2 9a3 3 0 0 1 0 6v2a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-2a3 3 0 0 1 0-6V7a2 2 0 0 0-2-2H4a2 2 0 0 0-2 2Z"/></svg>
            </div>
        </div>
        <div class="kpi-card danger spotlight-card anim d-4">
            <div>
                <div class="kpi-label">Churn Win-Back Risk</div>
                <div class="kpi-val count-up" style="color:var(--danger);" data-target="{{ kpis.churn_risk }}">0</div>
                <div class="kpi-trend" style="color:var(--danger);">45+ Days Inactive</div>
            </div>
            <div class="kpi-icon">
                <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><path d="M10.29 3.86L1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86a2 2 0 0 0-3.42 0z"/><line x1="12" y1="9" x2="12" y2="13"/><line x1="12" y1="17" x2="12.01" y2="17"/></svg>
            </div>
        </div>
    </div>

    <div class="grid-charts">
        <div class="card spotlight-card anim d-4">
            <div class="card-header">
                <h2>Monthly Club Revenue Trend</h2>
                <span class="card-sub">Interactive Chart</span>
            </div>
            <div style="height:250px;"><canvas id="salesChart"></canvas></div>
        </div>

        <div class="card spotlight-card anim d-5">
            <div class="card-header">
                <h2>Loyalty Tier Distribution</h2>
                <span class="card-sub">Bronze to VIP</span>
            </div>
            <div style="height:250px;"><canvas id="tierChart"></canvas></div>
        </div>
    </div>

    <div class="grid-2">
        <div class="card spotlight-card anim d-5">
            <div class="card-header">
                <h2>Top Whales by City</h2>
                <span class="card-sub">DENSE_RANK() • Click to Inspect</span>
            </div>
            {% for w in whales %}
            <div class="clickable-row" data-member-mobile="{{ w.MobileNumber }}" style="margin-bottom:14px; padding:8px; border-radius:12px;">
                <div style="display:flex; justify-content:space-between; font-size:13.5px; align-items:center;">
                    <span><span class="badge indigo">{{ w.City }} #{{ w.CityRank }}</span> <b style="margin-left:6px;">{{ w.FullName }}</b> <span style="color:var(--muted); font-size:12px;">({{ w.TierName }})</span></span>
                    <b>{{ "{:,.0f}".format(w.TotalNetSpent) }} T</b>
                </div>
                <div class="bar-track">
                    <div class="bar-fill" style="width: {{ (w.TotalNetSpent * 100 / max_spent) | round(1) }}%;"></div>
                </div>
            </div>
            {% endfor %}
        </div>

        <div class="card spotlight-card anim d-6">
            <div class="card-header">
                <h2>Top Brand Advocates</h2>
                <span class="card-sub">EXISTS (3+ Active Referrals)</span>
            </div>
            <div class="table-wrap">
                <table>
                    <thead><tr><th>Advocate</th><th>Mobile</th><th>Active Referrals</th></tr></thead>
                    <tbody>
                    {% for a in advocates %}
                    <tr class="clickable-row" data-member-mobile="{{ a.MobileNumber }}">
                        <td><b>{{ a.FullName }}</b></td>
                        <td class="mono">{{ a.MobileNumber }}</td>
                        <td><span class="badge mint">{{ a.ActiveReferred }} buyers</span></td>
                    </tr>
                    {% endfor %}
                    </tbody>
                </table>
            </div>
        </div>

        <div class="card spotlight-card anim d-6">
            <div class="card-header">
                <h2>Behavioral Churn Alert (30d)</h2>
                <span class="card-sub">ALL + NOT EXISTS</span>
            </div>
            <div class="table-wrap">
                <table>
                    <thead><tr><th>Member</th><th>Mobile</th><th>Last 30d Spend</th></tr></thead>
                    <tbody>
                    {% for c in churns %}
                    <tr class="clickable-row" data-member-mobile="{{ c.MobileNumber }}">
                        <td><b>{{ c.FullName }}</b></td>
                        <td class="mono">{{ c.MobileNumber }}</td>
                        <td><span class="badge red">{{ "{:,.0f}".format(c.RecentSpent) }} T</span></td>
                    </tr>
                    {% endfor %}
                    </tbody>
                </table>
            </div>
        </div>

        <div class="card spotlight-card anim d-7">
            <div class="card-header">
                <h2>Monthly Point Liability Balance</h2>
                <span class="card-sub">UNION ALL + GROUP BY</span>
            </div>
            <div class="table-wrap">
                <table>
                    <thead><tr><th>Month</th><th>Category</th><th>Total Points</th></tr></thead>
                    <tbody>
                    {% for b in balance %}
                    <tr>
                        <td><span class="badge gray mono">{{ b.ReportMonth }}</span></td>
                        <td>{{ b.PointCategory }}</td>
                        <td><b>{{ b.TotalPoints }}</b></td>
                    </tr>
                    {% endfor %}
                    </tbody>
                </table>
            </div>
        </div>
    </div>

    <script>
        if (typeof Chart !== 'undefined') {
            const sCtx = document.getElementById('salesChart').getContext('2d');
            const grad = sCtx.createLinearGradient(0, 0, 0, 250);
            grad.addColorStop(0, 'rgba(67, 81, 172, 0.36)');
            grad.addColorStop(1, 'rgba(172, 163, 217, 0.02)');

            new Chart(sCtx, {
                type: 'line',
                data: {
                    labels: {{ sales_labels_json | safe }},
                    datasets: [{
                        label: 'Net Revenue (Toman)',
                        data: {{ sales_values_json | safe }},
                        borderColor: '#4351AC',
                        backgroundColor: grad,
                        borderWidth: 3,
                        fill: true,
                        tension: 0.42,
                        pointBackgroundColor: '#FFFFFF',
                        pointBorderColor: '#4351AC',
                        pointBorderWidth: 3,
                        pointRadius: 5,
                        pointHoverRadius: 8
                    }]
                },
                options: {
                    responsive: true,
                    maintainAspectRatio: false,
                    plugins: { legend: { display: false } },
                    scales: {
                        y: { grid: { color: 'rgba(196,194,224,0.28)' }, ticks: { color: '#76788C' } },
                        x: { grid: { display: false }, ticks: { color: '#76788C' } }
                    }
                }
            });

            new Chart(document.getElementById('tierChart').getContext('2d'), {
                type: 'doughnut',
                data: {
                    labels: {{ tier_labels_json | safe }},
                    datasets: [{
                        data: {{ tier_values_json | safe }},
                        backgroundColor: ['#ACA3D9', '#95E8CA', '#6370E2', '#4351AC'],
                        borderWidth: 3,
                        borderColor: 'transparent',
                        hoverOffset: 10
                    }]
                },
                options: {
                    responsive: true,
                    maintainAspectRatio: false,
                    cutout: '66%',
                    plugins: { legend: { position: 'bottom', labels: { usePointStyle: true, padding: 14, color: '#76788C' } } }
                }
            });
        }
    </script>
    """
    return render_page(
        "dashboard",
        "Marketing Analytics Dashboard",
        "Real-time SQL Server intelligence, retention analytics & point liability",
        inner,
        kpis=kpis,
        whales=whales,
        max_spent=max_spent,
        advocates=advocates,
        churns=churns,
        balance=balance,
        sales_labels_json=json.dumps(sales_labels),
        sales_values_json=json.dumps(sales_values),
        tier_labels_json=json.dumps(tier_labels),
        tier_values_json=json.dumps(tier_values),
    )


# ==========================================================
# 2. Cashier POS
# ==========================================================
@app.route("/pos", methods=["GET", "POST"])
def pos():
    mobile = request.values.get("mobile", "").strip()
    member = None
    coupons = []
    branches = []

    conn = get_connection()
    cursor = conn.cursor()
    try:
        cursor.execute("SELECT BranchID, BranchName, City FROM Branches WHERE IsActive = 1;")
        branches = cursor.fetchall()

        if request.method == "POST" and request.form.get("action") == "purchase":
            try:
                branch_id = int(request.form.get("branch_id"))
                gross_amount = int(request.form.get("gross_amount"))
                coupon_code = request.form.get("coupon_code", "").strip() or None

                cursor.execute(
                    "EXEC dbo.sp_RecordPurchaseAndAwardPoints ?, ?, ?, ?",
                    (mobile, branch_id, gross_amount, coupon_code),
                )
                receipt = cursor.fetchone()
                conn.commit()
                flash(
                    f"Invoice #{receipt.PurchaseID} Completed! Discount: {receipt.DiscountAmount:,.0f} T | Net Paid: {receipt.NetAmount:,.0f} T | Points Earned: +{receipt.EarnedPoints} pts",
                    "success",
                )
            except ValueError:
                flash("Gross invoice amount must be a valid integer.", "error")
            except pyodbc.Error as e:
                conn.rollback()
                flash(f"Transaction Declined: {clean_sql_error(e)}", "error")

        if mobile:
            cursor.execute("SELECT * FROM dbo.fn_GetMemberDashboard(?);", (mobile,))
            member = cursor.fetchone()
            if not member:
                flash("No member found with this mobile number (Parameterized query blocked any injection).", "error")
            else:
                cursor.execute(
                    "SELECT CouponCode, RewardTitle, DaysUntilExpiry FROM dbo.vw_ActiveMemberCoupons WHERE MobileNumber = ?;",
                    (mobile,),
                )
                coupons = cursor.fetchall()
    finally:
        conn.close()

    tier_class = "tier-bronze"
    if member:
        t = member.CurrentTier.lower()
        if "vip" in t:
            tier_class = "tier-vip"
        elif "gold" in t:
            tier_class = "tier-gold"
        elif "silver" in t:
            tier_class = "tier-silver"

    inner = """
    <div class="card spotlight-card anim d-1">
        <div class="card-header">
            <h2>Instant Mobile Lookup</h2>
            <span class="card-sub">fn_GetMemberDashboard + UNIQUE Index</span>
        </div>
        <form method="get" style="display:flex; gap:12px; align-items:end; flex-wrap:wrap;">
            <div style="flex:1; min-width:240px;">
                <label>Customer 11-Digit Mobile Number</label>
                <input type="text" name="mobile" value="{{ mobile }}" placeholder="Enter mobile number..." style="margin-bottom:0;" required>
            </div>
            <button type="submit">Lookup Member</button>
        </form>
        <div class="demo-pills">
            <a class="pill" href="{{ url_for('pos', mobile='09121000001') }}">Ali Rezaei (VIP)</a>
            <a class="pill" href="{{ url_for('pos', mobile='09121000018') }}">Arash Yousefi (Near Silver Upgrade)</a>
            <a class="pill" href="{{ url_for('pos', mobile='09121000005') }}">Reza Hosseini (Expired Coupon)</a>
            <a class="pill danger" href="{{ url_for('pos', mobile=\"' OR '1'='1\") }}">Test SQL Injection</a>
        </div>
    </div>

    {% if member %}
    <div class="grid-2">
        <div class="card spotlight-card anim d-2">
            <div class="tilt-wrap">
                <div class="loyalty-card {{ tier_class }}">
                    <div class="lc-top">
                        <span style="font-weight:800; font-size:12.5px; letter-spacing:1.2px; opacity:0.9;">LOYALTYENGINE PASS</span>
                        <span class="lc-chip">{{ member.CurrentTier }}</span>
                    </div>
                    <div class="lc-name">{{ member.FullName }}</div>
                    <div class="lc-mobile mono">{{ member.MobileNumber }}</div>
                    <div class="lc-stats">
                        <div><div class="lbl">Available</div><div class="num">{{ member.AvailablePoints }} pts</div></div>
                        <div><div class="lbl">Lifetime</div><div class="num">{{ member.TotalLifetimePoints }} pts</div></div>
                        <div><div class="lbl">Status</div><div class="num" style="font-size:14px;">{{ member.ChurnStatus }}</div></div>
                    </div>
                </div>
            </div>

            <div class="card-header" style="margin-top:8px;">
                <h2>Active One-Time Coupons</h2>
                <span class="card-sub">{{ coupons|length }} Available</span>
            </div>
            {% if coupons %}
                <div class="table-wrap">
                    <table>
                        <thead><tr><th>Code</th><th>Reward</th><th>Expires</th></tr></thead>
                        <tbody>
                        {% for c in coupons %}
                        <tr>
                            <td><span class="badge indigo mono">{{ c.CouponCode }}</span></td>
                            <td>{{ c.RewardTitle }}</td>
                            <td><span class="badge mint">{{ c.DaysUntilExpiry }}d</span></td>
                        </tr>
                        {% endfor %}
                        </tbody>
                    </table>
                </div>
            {% else %}
                <p style="color:var(--muted); font-size:13px;">No active coupons for this member.</p>
            {% endif %}
        </div>

        <div class="card spotlight-card anim d-3">
            <div class="card-header">
                <h2>Record New Purchase</h2>
                <span class="card-sub">sp_RecordPurchaseAndAwardPoints</span>
            </div>
            <form method="post">
                <input type="hidden" name="action" value="purchase">
                <input type="hidden" name="mobile" value="{{ member.MobileNumber }}">
                <label>Store Branch</label>
                <select name="branch_id" required>
                    {% for b in branches %}
                    <option value="{{ b.BranchID }}">{{ b.BranchName }} ({{ b.City }})</option>
                    {% endfor %}
                </select>
                <label>Gross Invoice Amount (Toman)</label>
                <input type="number" name="gross_amount" placeholder="e.g. 500000" min="1" required>
                <label>One-Time Coupon Code (Optional)</label>
                <input type="text" name="coupon_code" placeholder="e.g. CPN-ACTV-004 or CPN-USED-001">
                <button type="submit" class="mint" style="width:100%;">Complete Checkout & Award Points</button>
            </form>
        </div>
    </div>
    {% endif %}
    """
    return render_page(
        "pos",
        "Cashier Point of Sale (POS)",
        "Instant mobile checkout, 3D membership pass & atomic coupon validation",
        inner,
        mobile=mobile,
        member=member,
        coupons=coupons,
        branches=branches,
        tier_class=tier_class,
    )


# ==========================================================
# 3. Members & Referral Network
# ==========================================================
@app.route("/register", methods=["GET", "POST"])
def register():
    conn = get_connection()
    cursor = conn.cursor()
    try:
        if request.method == "POST":
            full_name = request.form.get("full_name", "").strip()
            mobile = request.form.get("mobile", "").strip()
            birth_date = request.form.get("birth_date", "").strip() or None
            city = request.form.get("city", "").strip()
            district = request.form.get("district", "").strip() or None
            ref_mobile = request.form.get("ref_mobile", "").strip() or None

            try:
                cursor.execute(
                    "EXEC dbo.sp_RegisterMemberWithReferral ?, ?, ?, ?, ?, ?",
                    (full_name, mobile, birth_date, city, district, ref_mobile),
                )
                row = cursor.fetchone()
                conn.commit()
                msg = f"Member '{row.FullName}' registered (ID #{row.NewMemberID})!"
                if row.ReferrerID:
                    msg += " +100 referral bonus points & SMS queued for referrer."
                flash(msg, "success")
                return redirect(url_for("register"))
            except pyodbc.Error as e:
                conn.rollback()
                flash(clean_sql_error(e), "error")

        cursor.execute("SELECT MemberID, MemberName, MemberMobile, City, ReferrerName FROM dbo.vw_ReferralNetworkTree ORDER BY MemberID DESC;")
        tree = cursor.fetchall()
    finally:
        conn.close()

    inner = """
    <div class="card spotlight-card anim d-1">
        <div class="card-header">
            <h2>Quick Member Registration</h2>
            <span class="card-sub">sp_RegisterMemberWithReferral • Self-Referral Blocked</span>
        </div>
        <form method="post" class="grid-2">
            <div><label>Full Name *</label><input type="text" name="full_name" placeholder="e.g. Mina Rostami" required></div>
            <div><label>11-Digit Mobile Number *</label><input type="text" name="mobile" placeholder="0912..." required></div>
            <div><label>Birth Date (Optional)</label><input type="date" name="birth_date"></div>
            <div><label>City *</label><input type="text" name="city" value="Tehran" required></div>
            <div><label>District (Optional)</label><input type="text" name="district" placeholder="e.g. Vanak"></div>
            <div><label>Referrer Mobile (Optional)</label><input type="text" name="ref_mobile" placeholder="e.g. 09121000001"></div>
            <div style="grid-column: 1 / -1;"><button type="submit" class="mint">Register New Member</button></div>
        </form>
    </div>

    <div class="card spotlight-card anim d-2">
        <div class="card-header">
            <h2>Referral Network Tree (Click any row for 360° Drawer)</h2>
            <input type="text" data-table-filter="referral-table" placeholder="Filter members..." style="width:240px; margin:0; padding:8px 12px;">
        </div>
        <div class="table-wrap">
            <table id="referral-table">
                <thead><tr><th>ID</th><th>Member Name</th><th>Mobile</th><th>City</th><th>Referred By</th></tr></thead>
                <tbody>
                {% for r in tree %}
                <tr class="clickable-row" data-member-mobile="{{ r.MemberMobile }}">
                    <td>#{{ r.MemberID }}</td>
                    <td><b>{{ r.MemberName }}</b></td>
                    <td class="mono">{{ r.MemberMobile }}</td>
                    <td>{{ r.City }}</td>
                    <td>
                        {% if r.ReferrerName == 'Direct / Organic' %}
                            <span class="badge gray">Direct / Organic</span>
                        {% else %}
                            <span class="badge mint">{{ r.ReferrerName }}</span>
                        {% endif %}
                    </td>
                </tr>
                {% endfor %}
                </tbody>
            </table>
        </div>
    </div>
    """
    return render_page("register", "Members & Referral Network", "Register new customers and inspect the Self-Join referral tree", inner, tree=tree)


# ==========================================================
# 4. Reward Store & Coupon Issuance
# ==========================================================
@app.route("/rewards", methods=["GET", "POST"])
def rewards():
    mobile = request.values.get("mobile", "").strip()
    member = None
    catalog = []

    conn = get_connection()
    cursor = conn.cursor()
    try:
        if request.method == "POST":
            member_id = int(request.form.get("member_id"))
            reward_id = int(request.form.get("reward_id"))
            try:
                cursor.execute("EXEC dbo.sp_RedeemPointsForCoupon ?, ?", (member_id, reward_id))
                res = cursor.fetchone()
                conn.commit()
                flash(
                    f"Coupon Issued! Code: {res.CouponCode} | Reward: {res.RewardTitle} | Remaining: {res.RemainingAvailablePoints} pts",
                    "success",
                )
            except pyodbc.Error as e:
                conn.rollback()
                flash(clean_sql_error(e), "error")

        cursor.execute("SELECT RewardID, RewardTitle, RequiredPoints, ValidDays FROM RewardCatalog WHERE IsActive = 1 ORDER BY RequiredPoints;")
        catalog = cursor.fetchall()

        if mobile:
            cursor.execute("SELECT MemberID, FullName, MobileNumber, AvailablePoints FROM Members WHERE MobileNumber = ? AND IsActive = 1;", (mobile,))
            member = cursor.fetchone()
            if not member:
                flash("No member found with this mobile number.", "error")
    finally:
        conn.close()

    inner = """
    <div class="card spotlight-card anim d-1">
        <div class="card-header">
            <h2>Redeem Points for One-Time Coupons</h2>
            <span class="card-sub">sp_RedeemPointsForCoupon • Atomic Deduction</span>
        </div>
        <form method="get" style="display:flex; gap:12px; align-items:end; flex-wrap:wrap;">
            <div style="flex:1; min-width:240px;">
                <label>Member Mobile Number</label>
                <input type="text" name="mobile" value="{{ mobile }}" placeholder="09121000001" style="margin-bottom:0;" required>
            </div>
            <button type="submit">Load Member Balance</button>
        </form>
        <div class="demo-pills">
            <a class="pill" href="{{ url_for('rewards', mobile='09121000001') }}">Ali Rezaei (High Points)</a>
            <a class="pill danger" href="{{ url_for('rewards', mobile='09121000020') }}">Davood Maleki (90 pts — Test Insufficient)</a>
        </div>

        {% if member %}
            <div class="alert success" style="margin-top:16px; margin-bottom:4px;">
                <span>Member: <b>{{ member.FullName }}</b> — Available Balance: <b>{{ member.AvailablePoints }} pts</b></span>
            </div>
        {% endif %}

        <div class="reward-grid">
            {% for r in catalog %}
            <div class="reward-ticket spotlight-card anim d-2">
                <div>
                    <span class="badge indigo">{{ r.RequiredPoints }} Points</span>
                    <h3 style="margin:12px 0 6px; font-size:15.5px;">{{ r.RewardTitle }}</h3>
                    <p style="margin:0 0 16px; font-size:12.5px; color:var(--muted);">Valid for {{ r.ValidDays }} days after issuance</p>
                </div>
                {% if member %}
                <form method="post" style="margin:0;">
                    <input type="hidden" name="mobile" value="{{ member.MobileNumber }}">
                    <input type="hidden" name="member_id" value="{{ member.MemberID }}">
                    <input type="hidden" name="reward_id" value="{{ r.RewardID }}">
                    <button type="submit" style="width:100%;" class="{{ 'mint' if member.AvailablePoints >= r.RequiredPoints else 'soft' }}">
                        {{ 'Redeem Now' if member.AvailablePoints >= r.RequiredPoints else 'Test Insufficient Points' }}
                    </button>
                </form>
                {% else %}
                    <button type="button" class="soft" style="width:100%; opacity:0.65; cursor:default;">Lookup a member first</button>
                {% endif %}
            </div>
            {% endfor %}
        </div>
    </div>
    """
    return render_page("rewards", "Reward Store & Coupons", "Convert loyalty points into secure, expiring single-use vouchers", inner, mobile=mobile, member=member, catalog=catalog)


# ==========================================================
# 5. Periodic Operations & SMS Queue
# ==========================================================
@app.route("/operations", methods=["GET", "POST"])
def operations():
    conn = get_connection()
    cursor = conn.cursor()
    try:
        if request.method == "POST":
            action = request.form.get("action")
            try:
                if action == "expire":
                    cursor.execute("EXEC dbo.sp_ExpireOutdatedPoints;")
                    res = cursor.fetchone()
                    conn.commit()
                    flash(f"Expiration Job Complete: {res.ProcessedRowsCount} ledger rows processed, {res.TotalExpiredPoints} points expired.", "success")
                elif action == "winback":
                    cursor.execute("SELECT MemberID, FullName, MobileNumber, CampaignPriority FROM dbo.vw_ChurnWinBackTargets;")
                    targets = cursor.fetchall()
                    for t in targets:
                        msg = f"Hi {t.FullName}, we miss you! Visit us soon to claim your {t.CampaignPriority} reward."
                        cursor.execute(
                            "INSERT INTO SMSOutboxQueue (MemberID, MobileNumber, MessageType, MessageBody, SendStatus) VALUES (?, ?, 'ChurnWinBack', ?, 'Pending');",
                            (t.MemberID, t.MobileNumber, msg),
                        )
                    conn.commit()
                    flash(f"{len(targets)} Win-Back SMS messages queued successfully!", "success")
                return redirect(url_for("operations"))
            except pyodbc.Error as e:
                conn.rollback()
                flash(clean_sql_error(e), "error")

        cursor.execute("SELECT MemberID, FullName, MobileNumber, TierName, DaysInactive, CampaignPriority FROM dbo.vw_ChurnWinBackTargets;")
        targets = cursor.fetchall()

        cursor.execute("SELECT TOP 20 SMSID, MobileNumber, MessageType, SendStatus, MessageBody FROM SMSOutboxQueue ORDER BY SMSID DESC;")
        sms_list = cursor.fetchall()
    finally:
        conn.close()

    inner = """
    <div class="grid-2">
        <div class="card spotlight-card anim d-1">
            <div class="card-header">
                <h2>Expire Outdated Points</h2>
                <span class="card-sub">sp_ExpireOutdatedPoints</span>
            </div>
            <p style="font-size:13.5px; color:var(--muted); margin-top:0; line-height:1.6;">
                Atomically identifies expired ledger entries, logs negative deductions in PointLedger, and safely updates member balances without going negative.
            </p>
            <form method="post" style="margin:0;">
                <input type="hidden" name="action" value="expire">
                <button type="submit">Run Point Expiration Job</button>
            </form>
        </div>

        <div class="card spotlight-card anim d-2">
            <div class="card-header">
                <h2>Churn Win-Back Campaign</h2>
                <span class="badge red">{{ targets|length }} At-Risk Members</span>
            </div>
            <p style="font-size:13.5px; color:var(--muted); margin-top:0; line-height:1.6;">
                Injects personalized win-back SMS offers into SMSOutboxQueue for members with 2+ historical purchases who have been inactive for over 45 days.
            </p>
            {% if targets %}
            <form method="post" style="margin:0;">
                <input type="hidden" name="action" value="winback">
                <button type="submit" class="mint">Launch Win-Back SMS Campaign</button>
            </form>
            {% endif %}
        </div>
    </div>

    <div class="card spotlight-card anim d-3">
        <div class="card-header">
            <h2>Churn Win-Back Targets</h2>
            <span class="card-sub">vw_ChurnWinBackTargets</span>
        </div>
        <div class="table-wrap">
            <table>
                <thead><tr><th>Member</th><th>Mobile</th><th>Tier</th><th>Days Inactive</th><th>Priority</th></tr></thead>
                <tbody>
                {% for t in targets %}
                <tr class="clickable-row" data-member-mobile="{{ t.MobileNumber }}">
                    <td><b>{{ t.FullName }}</b></td>
                    <td class="mono">{{ t.MobileNumber }}</td>
                    <td>{{ t.TierName }}</td>
                    <td>{{ t.DaysInactive }} days</td>
                    <td><span class="badge {{ 'red' if 'VIP' in t.CampaignPriority else 'indigo' }}">{{ t.CampaignPriority }}</span></td>
                </tr>
                {% endfor %}
                </tbody>
            </table>
        </div>
    </div>

    <div class="card spotlight-card anim d-4">
        <div class="card-header">
            <h2>Automated SMS Outbox Queue</h2>
            <span class="card-sub">SMSOutboxQueue</span>
        </div>
        <div class="table-wrap">
            <table>
                <thead><tr><th>#</th><th>Mobile</th><th>Type</th><th>Status</th><th>Message Body</th></tr></thead>
                <tbody>
                {% for s in sms_list %}
                <tr>
                    <td>#{{ s.SMSID }}</td>
                    <td class="mono">{{ s.MobileNumber }}</td>
                    <td><span class="badge indigo">{{ s.MessageType }}</span></td>
                    <td><span class="badge {{ 'mint' if s.SendStatus=='Sent' else 'gray' }}">{{ s.SendStatus }}</span></td>
                    <td>{{ s.MessageBody }}</td>
                </tr>
                {% endfor %}
                </tbody>
            </table>
        </div>
    </div>
    """
    return render_page("operations", "Periodic Operations & SMS Queue", "Manage point expiration jobs, churn campaigns & live SMS logs", inner, targets=targets, sms_list=sms_list)


# ==========================================================
# 6. Defense Lab (Live One-Click Edge-Case Verification)
# ==========================================================
@app.route("/defense")
def defense_lab():
    tests = [
        ("used_coupon", "1. Redeemed Coupon Reuse", "Attempts to reuse already redeemed coupon CPN-USED-001."),
        ("expired_coupon", "2. Expired Coupon Check", "Attempts to apply expired coupon CPN-EXPR-009."),
        ("wrong_owner", "3. Cross-Member Coupon Theft", "Member #2 attempts to use Member #1's active coupon."),
        ("self_referral", "4. Self-Referral Prevention", "Attempts to register with identical member & referrer mobile."),
        ("insufficient_pts", "5. Negative Balance Guard", "Member #20 (90 pts) attempts to redeem 100-pt reward."),
        ("delete_purchase", "6. Block DELETE on Purchases", "Tests INSTEAD OF DELETE security trigger on Purchases."),
        ("delete_ledger", "7. Block DELETE on PointLedger", "Tests INSTEAD OF DELETE security trigger on PointLedger."),
        ("sql_injection", "8. SQL Injection Penetration", "Injects `' OR '1'='1` into parameterized lookup."),
    ]
    inner = """
    <div class="card spotlight-card anim d-1">
        <div class="card-header">
            <h2>Live SQL Server Defense Suite (Rollback Protected)</h2>
            <button id="run-all-defense" class="mint" type="button">Run All 8 Defense Tests</button>
        </div>
        <p style="font-size:13.5px; color:var(--muted); margin-top:0;">
            Every test executes directly against <b>LoyaltyEngineDB</b> and verifies that triggers, constraints, stored procedures, and parameterized queries block invalid or malicious operations without altering your data.
        </p>
        <div class="defense-grid">
            {% for tid, title, desc in tests %}
            <div class="test-card">
                <div>
                    <b style="font-size:14px;">{{ title }}</b>
                    <p style="font-size:12.5px; color:var(--muted); margin:6px 0 0;">{{ desc }}</p>
                </div>
                <button type="button" class="soft" data-defense-test="{{ tid }}" data-defense-title="{{ title }}">Run Test</button>
            </div>
            {% endfor %}
        </div>

        <h3 style="font-size:14px; margin:0 0 10px;">Live Execution Output</h3>
        <div id="defense-terminal" class="terminal-box">
            <div class="log-info">Ready. Click "Run All 8 Defense Tests" or any individual test card above...</div>
        </div>
    </div>
    """
    return render_page("defense", "SQL Security & Defense Lab", "One-click live verification of all database edge cases for presentation", inner, tests=tests)


# ==========================================================
# JSON API Endpoints (For 360° Drawer & Defense Lab)
# ==========================================================
@app.route("/api/member/<mobile>")
def api_member_detail(mobile):
    conn = get_connection()
    cursor = conn.cursor()
    try:
        cursor.execute("SELECT * FROM dbo.fn_GetMemberDashboard(?);", (mobile,))
        m = cursor.fetchone()
        if not m:
            return jsonify({"ok": False, "error": "Member not found."}), 404

        cursor.execute(
            "SELECT CouponCode, RewardTitle, DaysUntilExpiry FROM dbo.vw_ActiveMemberCoupons WHERE MobileNumber = ?;",
            (mobile,),
        )
        coupons = [
            {"code": c.CouponCode, "title": c.RewardTitle, "days_left": int(c.DaysUntilExpiry)}
            for c in cursor.fetchall()
        ]

        cursor.execute(
            """
            SELECT TOP 6 p.PurchaseID, b.BranchName, p.NetAmount, FORMAT(p.PurchaseDate, 'yyyy-MM-dd') AS PDate
            FROM Purchases p
            INNER JOIN Branches b ON p.BranchID = b.BranchID
            INNER JOIN Members m ON p.MemberID = m.MemberID
            WHERE m.MobileNumber = ?
            ORDER BY p.PurchaseDate DESC;
            """,
            (mobile,),
        )
        purchases = [
            {"id": int(p.PurchaseID), "branch": p.BranchName, "net": int(p.NetAmount), "date": p.PDate}
            for p in cursor.fetchall()
        ]

        return jsonify({
            "ok": True,
            "member": {
                "name": m.FullName,
                "mobile": m.MobileNumber,
                "tier": m.CurrentTier,
                "available_points": int(m.AvailablePoints),
                "lifetime_points": int(m.TotalLifetimePoints),
                "churn_status": m.ChurnStatus,
            },
            "coupons": coupons,
            "purchases": purchases,
        })
    finally:
        conn.close()


@app.route("/api/defense-test/<test_id>", methods=["POST"])
def api_defense_test(test_id):
    conn = get_connection()
    cursor = conn.cursor()
    try:
        if test_id == "sql_injection":
            cursor.execute("SELECT * FROM dbo.fn_GetMemberDashboard(?);", ("' OR '1'='1",))
            rows = cursor.fetchall()
            if len(rows) == 0:
                return jsonify({"passed": True, "message": "SQL Injection blocked! 0 rows leaked by parameterized query."})
            return jsonify({"passed": False, "message": "Unexpected rows returned!"})

        try:
            if test_id == "used_coupon":
                cursor.execute("EXEC dbo.sp_RecordPurchaseAndAwardPoints ?, ?, ?, ?", ("09121000001", 1, 500000, "CPN-USED-001"))
            elif test_id == "expired_coupon":
                cursor.execute("EXEC dbo.sp_RecordPurchaseAndAwardPoints ?, ?, ?, ?", ("09121000005", 3, 500000, "CPN-EXPR-009"))
            elif test_id == "wrong_owner":
                cursor.execute("EXEC dbo.sp_RecordPurchaseAndAwardPoints ?, ?, ?, ?", ("09121000002", 2, 500000, "CPN-ACTV-004"))
            elif test_id == "self_referral":
                cursor.execute("EXEC dbo.sp_RegisterMemberWithReferral ?, ?, ?, ?, ?, ?", ("Test User", "09129999999", None, "Tehran", None, "09129999999"))
            elif test_id == "insufficient_pts":
                cursor.execute("EXEC dbo.sp_RedeemPointsForCoupon ?, ?", (20, 1))
            elif test_id == "delete_purchase":
                cursor.execute("DELETE FROM Purchases WHERE PurchaseID = 1;")
            elif test_id == "delete_ledger":
                cursor.execute("DELETE FROM PointLedger WHERE LedgerID = 1;")
            else:
                return jsonify({"passed": False, "message": "Unknown test ID."})

            conn.rollback()
            return jsonify({"passed": False, "message": "Operation was NOT blocked as expected!"})
        except pyodbc.Error as e:
            conn.rollback()
            return jsonify({"passed": True, "message": f"Blocked by SQL Server -> {clean_sql_error(e)}"})
    finally:
        conn.close()


if __name__ == "__main__":
    print("🚀 LoyaltyEngine Studio is live at: http://127.0.0.1:5000")
    app.run(debug=True, port=5000)