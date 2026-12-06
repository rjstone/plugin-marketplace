// Writes <package-dir>/README.md (an npm package's README) from the repo's root README.md, with
// relative links and images rewritten to absolute GitHub URLs pinned to a release tag.
// Usage: node ci/scripts/npm-readme.mjs <repo-url> <repo-root> <package-dir> <tag>
// The shared npm publish workflow runs this before publishing a package that lives in a
// subfolder; a root package already has its README.
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

function absolute(target, repoUrl, tag, image) {
  if (/^(https?:\/\/|mailto:|#)/i.test(target) || target === "") return target;
  const path = target.replace(/^(\.\/)+/, "").replace(/^\/+/, "");
  return `${repoUrl}/${image ? "raw" : "blob"}/${tag}/${path}`;
}

// Rewrites inline links and images `[text](target "title")` outside fenced code blocks.
export function rewriteLinks(markdown, repoUrl, tag) {
  let fenced = false;
  return markdown
    .split("\n")
    .map((line) => {
      if (/^\s*(```|~~~)/.test(line)) { fenced = !fenced; return line; }
      if (fenced) return line;
      return line.replace(/(!?)\[([^\]]*)\]\(\s*([^)\s]+)((?:\s+"[^"]*")?)\s*\)/g,
        (_m, bang, text, target, title) => `${bang}[${text}](${absolute(target, repoUrl, tag, bang === "!")}${title})`);
    })
    .join("\n");
}

function usage(message) {
  console.error(`${message}\nusage: node ci/scripts/npm-readme.mjs <repo-url> <repo-root> <package-dir> vX.Y.Z`);
  process.exit(2);
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  const [repoUrl, repoRoot, packageDir, tag] = process.argv.slice(2);
  if (!/^https:\/\/github\.com\/[\w.-]+\/[\w.-]+$/.test(repoUrl ?? "")) usage("repo-url must be https://github.com/<owner>/<repo>");
  if (!repoRoot) usage("repo-root is required");
  if (!packageDir || packageDir === "." || packageDir.startsWith("/") || packageDir.split(/[\\/]/).includes("..")) {
    usage('package-dir must be a relative subfolder (not "." and no "..")');
  }
  if (!/^v\d+\.\d+\.\d+$/.test(tag ?? "")) usage("tag must be vX.Y.Z");
  const out = join(repoRoot, packageDir, "README.md");
  mkdirSync(dirname(out), { recursive: true });
  writeFileSync(out, rewriteLinks(readFileSync(join(repoRoot, "README.md"), "utf8"), repoUrl, tag));
  console.log(`wrote ${out} for ${tag}`);
}
