// Takes a picture of preview pages: node shot.js <width> <height> <page.html>...
// Needs playwright. Each picture lands next to its page.
const { chromium } = require("playwright");

(async () => {
	const [width, height, ...pages] = process.argv.slice(2);
	const browser = await chromium.launch();
	for (const page of pages) {
		const tab = await browser.newPage({ viewport: { width: +width, height: +height }, deviceScaleFactor: 2 });
		await tab.goto("file://" + require("path").resolve(page));
		await tab.evaluate(() => document.fonts.ready);
		await tab.screenshot({ path: page.replace(/\.html$/, ".png") });
	}
	await browser.close();
})();
