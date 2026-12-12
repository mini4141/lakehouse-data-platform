"""Headless screenshots: screenshot.py <url> <out.png> [wait_ms] [width] [height]. Runs inside the Playwright image."""
import os
import sys

from playwright.sync_api import sync_playwright

url, out = sys.argv[1], sys.argv[2]
wait_ms = int(sys.argv[3]) if len(sys.argv) > 3 else 3000
width = int(sys.argv[4]) if len(sys.argv) > 4 else 1440
height = int(sys.argv[5]) if len(sys.argv) > 5 else 900

with sync_playwright() as p:
    browser = p.chromium.launch()
    page = browser.new_page(locale="en-US", timezone_id="UTC", viewport={"width": width, "height": height})
    page.on("requestfailed", lambda r: print("requestfailed", r.url, r.failure))
    page.on("console", lambda m: m.type == "error" and print("console", m.text[:200]))
    page.on("pageerror", lambda e: print("pageerror", str(e)[:300]))
    page.on("response", lambda r: r.status >= 400 and print("http", r.status, r.url[:120]))
    page.goto(url, wait_until=os.environ.get("WAIT_UNTIL", "networkidle"), timeout=60000)
    page.wait_for_timeout(wait_ms)
    page.keyboard.press("Escape")  # closes first-visit dialogs
    for _ in range(3):  # Argo shows a survey and a release-notes dialog on first visit
        try:
            page.locator("text=\u00d7").first.click(timeout=1500)
            page.wait_for_timeout(500)
        except Exception:
            break
    page.wait_for_timeout(1000)
    page.screenshot(path=out, full_page=False)
    browser.close()
print("saved", out)
