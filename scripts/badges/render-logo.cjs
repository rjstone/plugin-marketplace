// Renders one badge with a logo, using the locked badge-maker API (its CLI takes no logo).
//   node render-logo.cjs LABEL MESSAGE COLOR LOGO.svg   (SVG on stdout)
// The logo is a one-path icon (Simple Icons); it is drawn white, as shields.io does on a
// dark label.
const { makeBadge } = require('badge-maker');
const fs = require('fs');

const [label, message, color, logoFile] = process.argv.slice(2);
if (!logoFile) {
  console.error('usage: render-logo.cjs LABEL MESSAGE COLOR LOGO.svg');
  process.exit(2);
}
const icon = fs.readFileSync(logoFile, 'utf8').replace('<svg ', '<svg fill="#fff" ');
const logoBase64 = 'data:image/svg+xml;base64,' + Buffer.from(icon).toString('base64');
process.stdout.write(makeBadge({ label, message, color, logoBase64 }) + '\n');
