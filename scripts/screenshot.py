"""Headless screenshots: screenshot.py <url> <out.png> [wait_ms] [width] [height]. Runs inside the Playwright image."""
import sys

from playwright.sync_api import sync_playwright

url, out = sys.argv[1], sys.argv[2]
wait_ms = int(sys.argv[3]) if len(sys.argv) > 3 else 3000
width = int(sys.argv[4]) if len(sys.argv) > 4 else 1440
height = int(sys.argv[5]) if len(sys.argv) > 5 else 900

with sync_playwright() as p:
    browser = p.chromium.launch()
    page = browser.new_page(viewport={"width": width, "height": height})
    page.goto(url, wait_until="networkidle", timeout=60000)
    page.wait_for_timeout(wait_ms)
    page.screenshot(path=out, full_page=False)
    browser.close()
print("saved", out)
