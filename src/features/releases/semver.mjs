const number = "(?:0|[1-9][0-9]*)";
const prereleaseId = `(?:${number}|[0-9A-Za-z-]*[A-Za-z-][0-9A-Za-z-]*)`;
const identifier = "[0-9A-Za-z-]+";
const semver = new RegExp(
  `^(${number})\\.(${number})\\.(${number})(?:-(${prereleaseId}(?:\\.${prereleaseId})*))?(?:\\+${identifier}(?:\\.${identifier})*)?$`,
);
const stableVersion = new RegExp(`^${number}\\.${number}\\.${number}$`);
const numericId = /^[0-9]+$/;

/** @param {string} value */
export function isStableVersion(value) {
  return stableVersion.test(value) && value.trim() === value;
}

/** @param {string} value */
function parse(value) {
  const match = semver.exec(value);
  if (!match || value.trim() !== value) throw new Error(`SemVer inválido: ${value}`);
  const [, major, minor, patch, prerelease] = match;
  return { core: [major, minor, patch], prerelease: prerelease?.split(".") ?? [] };
}

/** @param {string} left @param {string} right */
function lexical(left, right) {
  return left === right ? 0 : left < right ? -1 : 1;
}

/** @param {string} left @param {string} right */
function numeric(left, right) {
  return Math.sign(left.length - right.length) || lexical(left, right);
}

/** @param {string} left @param {string} right */
export function compareSemVer(left, right) {
  const a = parse(left);
  const b = parse(right);
  for (let index = 0; index < a.core.length; index++) {
    const order = numeric(a.core[index], b.core[index]);
    if (order) return order;
  }
  if (!a.prerelease.length || !b.prerelease.length) {
    return Number(!a.prerelease.length) - Number(!b.prerelease.length);
  }
  for (let index = 0; index < Math.min(a.prerelease.length, b.prerelease.length); index++) {
    const first = a.prerelease[index];
    const second = b.prerelease[index];
    const firstNumeric = numericId.test(first);
    const secondNumeric = numericId.test(second);
    const order = firstNumeric && secondNumeric
      ? numeric(first, second)
      : Number(secondNumeric) - Number(firstNumeric) || lexical(first, second);
    if (order) return order;
  }
  return Math.sign(a.prerelease.length - b.prerelease.length);
}
