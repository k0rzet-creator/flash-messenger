const fs = require("fs");
const path = require("path");

// Vite writes hashed files into server/public/assets. Because the whole server/public
// directory is also the static root (with HTML pages we must keep), emptyOutDir is off.
// Clear only the hashed asset folder so old builds do not accumulate forever.
const assets = path.resolve(__dirname, "..", "..", "server", "public", "assets");
if (fs.existsSync(assets)) {
    fs.rmSync(assets, { recursive: true, force: true });
    console.log("cleaned", assets);
}
