/* ==========================================================================
   LoyaltyEngine Studio — Motion, 3D Tilt, Command Palette & Live Defense Lab
   ========================================================================== */

document.addEventListener("DOMContentLoaded", () => {
    initThemeToggle();
    initRouteProgress();
    initSpotlightCards();
    init3DTiltCards();
    initButtonRipples();
    initAnimatedCounters();
    initCommandPalette();
    initTableFilters();
    initMemberDrawer();
    initDefenseLab();

    if (document.querySelector('.alert[data-flash="success"]')) {
        triggerConfetti();
    }
});

/* --------------------------------------------------------------------------
   1. Dark / Light Studio Theme Toggle (Persisted in localStorage)
   -------------------------------------------------------------------------- */
function initThemeToggle() {
    const saved = localStorage.getItem("le_theme") || "light";
    document.documentElement.setAttribute("data-theme", saved);
    updateThemeIcon(saved);

    const btn = document.getElementById("theme-toggle");
    if (!btn) return;

    btn.addEventListener("click", () => {
        const current = document.documentElement.getAttribute("data-theme") || "light";
        const next = current === "dark" ? "light" : "dark";
        document.documentElement.setAttribute("data-theme", next);
        localStorage.setItem("le_theme", next);
        updateThemeIcon(next);
        window.dispatchEvent(new CustomEvent("themeChanged", { detail: { theme: next } }));
    });
}

function updateThemeIcon(theme) {
    const btn = document.getElementById("theme-toggle");
    if (!btn) return;
    btn.innerHTML =
        theme === "dark"
            ? `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><circle cx="12" cy="12" r="5"/><line x1="12" y1="1" x2="12" y2="3"/><line x1="12" y1="21" x2="12" y2="23"/><line x1="4.22" y1="4.22" x2="5.64" y2="5.64"/><line x1="18.36" y1="18.36" x2="19.78" y2="19.78"/><line x1="1" y1="12" x2="3" y2="12"/><line x1="21" y1="12" x2="23" y2="12"/><line x1="4.22" y1="19.78" x2="5.64" y2="18.36"/><line x1="18.36" y1="5.64" x2="19.78" y2="4.22"/></svg>`
            : `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>`;
}

/* --------------------------------------------------------------------------
   2. Smooth Top Loading Bar on Navigation & Form Submit
   -------------------------------------------------------------------------- */
function initRouteProgress() {
    const bar = document.getElementById("page-progress");
    if (!bar) return;

    const startProgress = () => {
        bar.style.opacity = "1";
        bar.style.width = "72%";
    };

    document.querySelectorAll("a[href]").forEach((link) => {
        const href = link.getAttribute("href");
        if (href && href.startsWith("/") && !link.hasAttribute("data-no-progress")) {
            link.addEventListener("click", startProgress);
        }
    });

    document.querySelectorAll("form").forEach((form) => {
        form.addEventListener("submit", startProgress);
    });
}

/* --------------------------------------------------------------------------
   3. Cursor-Tracking Spotlight Glow on Cards
   -------------------------------------------------------------------------- */
function initSpotlightCards() {
    document.querySelectorAll(".spotlight-card").forEach((card) => {
        card.addEventListener("mousemove", (e) => {
            const rect = card.getBoundingClientRect();
            const x = ((e.clientX - rect.left) / rect.width) * 100;
            const y = ((e.clientY - rect.top) / rect.height) * 100;
            card.style.setProperty("--mx", `${x}%`);
            card.style.setProperty("--my", `${y}%`);
        });
    });
}

/* --------------------------------------------------------------------------
   4. 3D Holographic Tilt Effect on Digital Loyalty Pass
   -------------------------------------------------------------------------- */
function init3DTiltCards() {
    document.querySelectorAll(".tilt-wrap").forEach((wrap) => {
        const card = wrap.querySelector(".loyalty-card");
        if (!card) return;

        wrap.addEventListener("mousemove", (e) => {
            const rect = wrap.getBoundingClientRect();
            const x = (e.clientX - rect.left) / rect.width - 0.5;
            const y = (e.clientY - rect.top) / rect.height - 0.5;
            const rotateX = (-y * 14).toFixed(2);
            const rotateY = (x * 16).toFixed(2);
            card.style.transform = `rotateX(${rotateX}deg) rotateY(${rotateY}deg) scale(1.02)`;
        });

        wrap.addEventListener("mouseleave", () => {
            card.style.transform = "rotateX(0deg) rotateY(0deg) scale(1)";
        });
    });
}

/* --------------------------------------------------------------------------
   5. Tactile Material Ripple Effect on Buttons
   -------------------------------------------------------------------------- */
function initButtonRipples() {
    document.querySelectorAll("button").forEach((btn) => {
        btn.addEventListener("click", function (e) {
            const rect = this.getBoundingClientRect();
            const size = Math.max(rect.width, rect.height);
            const dot = document.createElement("span");
            dot.className = "ripple-dot";
            dot.style.width = dot.style.height = `${size}px`;
            dot.style.left = `${e.clientX - rect.left - size / 2}px`;
            dot.style.top = `${e.clientY - rect.top - size / 2}px`;
            this.appendChild(dot);
            setTimeout(() => dot.remove(), 600);
        });
    });
}

/* --------------------------------------------------------------------------
   6. Smooth Cubic Ease-Out Animated KPI Counters
   -------------------------------------------------------------------------- */
function initAnimatedCounters() {
    document.querySelectorAll(".count-up").forEach((el) => {
        const target = parseInt(el.dataset.target || "0", 10);
        const suffix = el.dataset.suffix || "";
        const duration = 950;
        const start = performance.now();

        const step = (now) => {
            const progress = Math.min((now - start) / duration, 1);
            const eased = 1 - Math.pow(1 - progress, 3);
            const current = Math.floor(eased * target);
            el.textContent = current.toLocaleString("en-US") + suffix;
            if (progress < 1) {
                requestAnimationFrame(step);
            } else {
                el.textContent = target.toLocaleString("en-US") + suffix;
            }
        };
        requestAnimationFrame(step);
    });
}

/* --------------------------------------------------------------------------
   7. Global Command Palette (Ctrl + K / Cmd + K)
   -------------------------------------------------------------------------- */
function initCommandPalette() {
    const backdrop = document.getElementById("cmd-backdrop");
    const input = document.getElementById("cmd-input");
    const trigger = document.getElementById("cmd-trigger");
    if (!backdrop || !input) return;

    const openModal = () => {
        backdrop.classList.add("open");
        input.value = "";
        filterCommands("");
        setTimeout(() => input.focus(), 40);
    };

    const closeModal = () => {
        backdrop.classList.remove("open");
    };

    if (trigger) trigger.addEventListener("click", openModal);

    document.addEventListener("keydown", (e) => {
        if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "k") {
            e.preventDefault();
            backdrop.classList.contains("open") ? closeModal() : openModal();
        } else if (e.key === "Escape" && backdrop.classList.contains("open")) {
            closeModal();
        }
    });

    backdrop.addEventListener("click", (e) => {
        if (e.target === backdrop) closeModal();
    });

    const filterCommands = (query) => {
        const q = query.trim().toLowerCase();
        backdrop.querySelectorAll(".cmd-item").forEach((item) => {
            const text = item.textContent.toLowerCase();
            item.style.display = text.includes(q) ? "flex" : "none";
        });
    };

    input.addEventListener("input", (e) => filterCommands(e.target.value));
}

/* --------------------------------------------------------------------------
   8. Instant Client-Side Table Search Filter
   -------------------------------------------------------------------------- */
function initTableFilters() {
    document.querySelectorAll("[data-table-filter]").forEach((input) => {
        const tableId = input.dataset.tableFilter;
        const table = document.getElementById(tableId);
        if (!table) return;

        input.addEventListener("input", () => {
            const q = input.value.trim().toLowerCase();
            const rows = table.querySelectorAll("tbody tr");
            rows.forEach((row) => {
                row.style.display = row.textContent.toLowerCase().includes(q) ? "" : "none";
            });
        });
    });
}

/* --------------------------------------------------------------------------
   9. Member 360° Slide-Over Drawer (Live AJAX Inspection)
   -------------------------------------------------------------------------- */
function initMemberDrawer() {
    const backdrop = document.getElementById("member-drawer");
    const content = document.getElementById("drawer-content");
    const closeBtn = document.getElementById("drawer-close");
    if (!backdrop || !content) return;

    const closeDrawer = () => backdrop.classList.remove("open");
    if (closeBtn) closeBtn.addEventListener("click", closeDrawer);
    backdrop.addEventListener("click", (e) => {
        if (e.target === backdrop) closeDrawer();
    });
    document.addEventListener("keydown", (e) => {
        if (e.key === "Escape") closeDrawer();
    });

    document.querySelectorAll("[data-member-mobile]").forEach((el) => {
        el.addEventListener("click", async () => {
            const mobile = el.dataset.memberMobile;
            if (!mobile) return;
            backdrop.classList.add("open");
            content.innerHTML = `<div style="padding:40px 0; text-align:center; color:var(--muted);">Loading live 360° profile from SQL Server...</div>`;

            try {
                const res = await fetch(`/api/member/${encodeURIComponent(mobile)}`);
                const data = await res.json();
                if (!data.ok) {
                    content.innerHTML = `<div class="alert error">${data.error || "Member not found."}</div>`;
                    return;
                }
                const m = data.member;
                const tierLow = (m.tier || "").toLowerCase();
                let tierCls = "tier-bronze";
                if (tierLow.includes("vip")) tierCls = "tier-vip";
                else if (tierLow.includes("gold")) tierCls = "tier-gold";
                else if (tierLow.includes("silver")) tierCls = "tier-silver";

                const purchasesHtml = data.purchases.length
                    ? data.purchases
                          .map(
                              (p) => `
                        <tr>
                            <td>#${p.id}</td>
                            <td>${p.branch}</td>
                            <td><b>${Number(p.net).toLocaleString()} T</b></td>
                            <td><span class="badge gray">${p.date}</span></td>
                        </tr>`
                          )
                          .join("")
                    : `<tr><td colspan="4" style="color:var(--muted); text-align:center;">No purchase history yet.</td></tr>`;

                const couponsHtml = data.coupons.length
                    ? data.coupons
                          .map(
                              (c) => `
                        <div style="display:flex; justify-content:space-between; align-items:center; padding:10px 12px; background:var(--bg-subtle); border-radius:12px; margin-bottom:8px;">
                            <div>
                                <span class="badge indigo mono">${c.code}</span>
                                <div style="font-size:12px; color:var(--muted); margin-top:4px;">${c.title}</div>
                            </div>
                            <span class="badge mint">${c.days_left}d left</span>
                        </div>`
                          )
                          .join("")
                    : `<p style="font-size:13px; color:var(--muted);">No active coupons.</p>`;

                content.innerHTML = `
                    <div class="loyalty-card ${tierCls}" style="margin-bottom:18px;">
                        <div class="lc-top">
                            <span style="font-weight:800; font-size:12px; letter-spacing:1px;">LOYALTYENGINE PASS</span>
                            <span class="lc-chip">${m.tier}</span>
                        </div>
                        <div class="lc-name">${m.name}</div>
                        <div class="lc-mobile mono">${m.mobile}</div>
                        <div class="lc-stats">
                            <div><div class="lbl">Available</div><div class="num">${m.available_points}</div></div>
                            <div><div class="lbl">Lifetime</div><div class="num">${m.lifetime_points}</div></div>
                            <div><div class="lbl">Status</div><div class="num" style="font-size:14px;">${m.churn_status}</div></div>
                        </div>
                    </div>

                    <div style="display:flex; gap:10px; margin-bottom:20px;">
                        <a href="/pos?mobile=${encodeURIComponent(m.mobile)}" style="flex:1; text-align:center; text-decoration:none;" class="pill">Open in Cashier POS</a>
                        <a href="/rewards?mobile=${encodeURIComponent(m.mobile)}" style="flex:1; text-align:center; text-decoration:none;" class="pill">Redeem Rewards</a>
                    </div>

                    <h3 style="font-size:14px; margin:0 0 10px;">Active Coupons</h3>
                    ${couponsHtml}

                    <h3 style="font-size:14px; margin:18px 0 10px;">Recent Purchases</h3>
                    <div class="table-wrap">
                        <table>
                            <thead><tr><th>ID</th><th>Branch</th><th>Net Paid</th><th>Date</th></tr></thead>
                            <tbody>${purchasesHtml}</tbody>
                        </table>
                    </div>
                `;
            } catch (err) {
                content.innerHTML = `<div class="alert error">Failed to fetch member details.</div>`;
            }
        });
    });
}

/* --------------------------------------------------------------------------
   10. Live Defense Lab AJAX Runner (Tests All SQL Edge Cases Safely)
   -------------------------------------------------------------------------- */
function initDefenseLab() {
    const terminal = document.getElementById("defense-terminal");
    if (!terminal) return;

    const appendLog = (htmlLine) => {
        const div = document.createElement("div");
        div.innerHTML = htmlLine;
        terminal.appendChild(div);
        terminal.scrollTop = terminal.scrollHeight;
    };

    const runSingleTest = async (testId, title) => {
        appendLog(`<span class="log-info">[RUN]</span> Executing <b>${title}</b>...`);
        try {
            const res = await fetch(`/api/defense-test/${encodeURIComponent(testId)}`, { method: "POST" });
            const data = await res.json();
            if (data.passed) {
                appendLog(`<span class="log-pass">[PASS]</span> ${data.message}`);
            } else {
                appendLog(`<span class="log-err">[FAIL]</span> ${data.message}`);
            }
            return data.passed;
        } catch (err) {
            appendLog(`<span class="log-err">[ERROR]</span> Network or server error.`);
            return false;
        }
    };

    document.querySelectorAll("[data-defense-test]").forEach((btn) => {
        btn.addEventListener("click", async () => {
            const id = btn.dataset.defenseTest;
            const title = btn.dataset.defenseTitle || id;
            const original = btn.textContent;
            btn.disabled = true;
            btn.textContent = "Running...";
            const ok = await runSingleTest(id, title);
            btn.disabled = false;
            btn.textContent = original;
            if (ok) triggerConfetti(35);
        });
    });

    const runAllBtn = document.getElementById("run-all-defense");
    if (runAllBtn) {
        runAllBtn.addEventListener("click", async () => {
            terminal.innerHTML = `<div class="log-info">=== Starting Full SQL Server Defense Suite (Rollback Protected) ===</div>`;
            const buttons = Array.from(document.querySelectorAll("[data-defense-test]"));
            runAllBtn.disabled = true;
            runAllBtn.textContent = "Running Full Suite...";

            let passedCount = 0;
            for (const b of buttons) {
                const ok = await runSingleTest(b.dataset.defenseTest, b.dataset.defenseTitle);
                if (ok) passedCount++;
                await new Promise((r) => setTimeout(r, 220));
            }

            appendLog(
                `<div style="margin-top:8px; border-top:1px solid #2A2E45; padding-top:8px;" class="log-pass">=== Suite Completed: ${passedCount}/${buttons.length} Defense Checks Passed! ===</div>`
            );
            runAllBtn.disabled = false;
            runAllBtn.textContent = "Run All 8 Defense Tests";
            if (passedCount === buttons.length) triggerConfetti(95);
        });
    }
}

/* --------------------------------------------------------------------------
   11. Celebratory Confetti Engine
   -------------------------------------------------------------------------- */
function triggerConfetti(count = 70) {
    const canvas = document.getElementById("confetti-canvas");
    if (!canvas) return;
    const ctx = canvas.getContext("2d");
    canvas.width = window.innerWidth;
    canvas.height = window.innerHeight;

    const colors = ["#4351AC", "#ACA3D9", "#95E8CA", "#26996C", "#F59E0B", "#7367F0"];
    const pieces = Array.from({ length: count }, () => ({
        x: Math.random() * canvas.width,
        y: -20 - Math.random() * 140,
        w: 7 + Math.random() * 6,
        h: 5 + Math.random() * 5,
        vx: (Math.random() - 0.5) * 4.5,
        vy: 3.2 + Math.random() * 4.8,
        rot: Math.random() * 360,
        vr: (Math.random() - 0.5) * 11,
        color: colors[Math.floor(Math.random() * colors.length)],
    }));

    let frame = 0;
    const render = () => {
        ctx.clearRect(0, 0, canvas.width, canvas.height);
        pieces.forEach((p) => {
            p.x += p.vx;
            p.y += p.vy;
            p.rot += p.vr;
            ctx.save();
            ctx.translate(p.x, p.y);
            ctx.rotate((p.rot * Math.PI) / 180);
            ctx.fillStyle = p.color;
            ctx.globalAlpha = Math.max(0, 1 - frame / 115);
            ctx.fillRect(-p.w / 2, -p.h / 2, p.w, p.h);
            ctx.restore();
        });
        frame++;
        if (frame < 120) {
            requestAnimationFrame(render);
        } else {
            ctx.clearRect(0, 0, canvas.width, canvas.height);
        }
    };
    requestAnimationFrame(render);
}