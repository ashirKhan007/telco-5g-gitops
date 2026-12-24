// Runs every query of the dashboard against Prometheus, then takes a screenshot of it in Grafana.
// Usage: node scripts/dashboard.js FILE.png. Needs Grafana on port 3000 and Prometheus on port 9090.
const { execFileSync } = require("child_process");
const { chromium } = require("playwright-core");

const kubectl = (...args) => execFileSync("kubectl", ["-n", "monitoring", ...args], { encoding: "utf8" });

(async () => {
  const config = JSON.parse(kubectl("get", "configmap", "core-5g-dashboard", "-o", "json"));
  const dashboard = JSON.parse(config.data["core-5g-overview.json"]);
  for (const panel of dashboard.panels) {
    for (const target of panel.targets ?? []) {
      const query = target.expr.replaceAll("$__rate_interval", "2m");
      const answer = await (await fetch("http://localhost:9090/api/v1/query?" + new URLSearchParams({ query }))).json();
      if (answer.status !== "success") throw new Error(`${panel.title}: ${answer.error}`);
      const rows = answer.data.result;
      console.log(`QUERY ${panel.title} [${target.refId}] series=${rows.length} first=${rows[0]?.value[1] ?? "none"}`);
    }
  }

  const secret = JSON.parse(kubectl("get", "secret", "monitoring-grafana", "-o", "json")).data;
  const login = [secret["admin-user"], secret["admin-password"]].map((v) => Buffer.from(v, "base64").toString()).join(":");
  const browser = await chromium.launch({ channel: "chrome" });
  const page = await browser.newPage({
    viewport: { width: 1600, height: 1720 },
    extraHTTPHeaders: { Authorization: "Basic " + Buffer.from(login).toString("base64") },
  });
  await page.goto(`http://localhost:3000/d/${dashboard.uid}?kiosk&theme=dark&from=now-10m&to=now`);
  await page.getByText(dashboard.panels[0].title).first().waitFor({ timeout: 60000 });
  await page.waitForTimeout(20000);
  await page.screenshot({ path: process.argv[2] });
  await browser.close();
})().catch((error) => { console.error(error); process.exit(1); });
