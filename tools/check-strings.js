#!/usr/bin/env node
// Checks Localization/strings-draft.json. Run from the repository root:
//   node tools/check-strings.js
// 1. Keys are unique and well-formed; both languages are present, not empty,
//    without stray whitespace; both use the same {placeholders}.
// 2. Every case of the enums whose values the app must put into words has a
//    text: a case added in Swift without a text makes this script fail.
const fs = require('fs');
const catalog = JSON.parse(fs.readFileSync('Localization/strings-draft.json', 'utf8'));
const problems = [];
const keys = new Set();
const placeholders = text => [...text.matchAll(/\{([a-zA-Z]+)\}/g)].map(m => m[1]).sort().join(',');
for (const entry of catalog.strings) {
  if (!/^[a-z][A-Za-z0-9]*(\.[a-zA-Z][A-Za-z0-9]*)+$/.test(entry.key)) problems.push(`bad key: ${entry.key}`);
  if (keys.has(entry.key)) problems.push(`duplicate key: ${entry.key}`);
  keys.add(entry.key);
  for (const language of catalog.languages) {
    const text = entry[language];
    if (typeof text !== 'string' || text.length === 0) { problems.push(`${entry.key}: no ${language} text`); continue; }
    if (text !== text.trim() || /\s{2,}/.test(text)) problems.push(`${entry.key}: stray whitespace in ${language}`);
    if (/[{}]/.test(text.replace(/\{[a-zA-Z]+\}/g, ''))) problems.push(`${entry.key}: unbalanced braces in ${language}`);
  }
  if (placeholders(entry.en || '') !== placeholders(entry.uk || '')) problems.push(`${entry.key}: placeholders differ`);
  if (/[a-zA-Z]{4,}/.test((entry.uk || '').replace(/\{[a-zA-Z]+\}/g, '').replace(/Kartka|Wallet|UPC-A|PIN|UAH|RRGGBBAA|true|false/g, ''))) {
    problems.push(`${entry.key}: Latin word left in the Ukrainian text`);
  }
}

// Case names of a Swift enum, read from its source text.
function cases(file, enumName) {
  const source = fs.readFileSync(file, 'utf8');
  const start = source.search(new RegExp(`enum ${enumName}\\b[^{]*\\{`));
  if (start < 0) { problems.push(`enum ${enumName} not found in ${file}`); return []; }
  let depth = 0, end = start;
  for (let i = source.indexOf('{', start); i < source.length; i++) {
    if (source[i] === '{') depth++;
    if (source[i] === '}' && --depth === 0) { end = i; break; }
  }
  const body = source.slice(start, end).split('\n').filter(line => /^\s*case\s/.test(line))
    .map(line => line.replace(/\/\/.*$/, '').replace(/\([^)]*\)/g, '')).join('\n');
  return [...body.matchAll(/(?:case|,)\s*([a-z][A-Za-z0-9]*)/g)].map(m => m[1]);
}
const covered = [
  ['Packages/CWDomain/Sources/CWDomain/ItemValidator.swift', 'ValidationIssue', 'item.issue.'],
  ['Packages/CWDomain/Sources/CWDomain/Symbology.swift', 'PayloadIssue', 'payload.issue.'],
  ['Packages/CWDomain/Sources/CWDomain/Receipt.swift', 'ReceiptIssue', 'receipt.issue.'],
  ['Packages/CWImportExport/Sources/CWImportExport/ImportProblem.swift', 'Code', 'import.problem.'],
  ['Packages/CWImportExport/Sources/CWImportExport/PKPassFile.swift', 'PKPassError', 'pass.error.'],
  ['Packages/CWDomain/Sources/CWDomain/WalletItem.swift', 'ItemKind', 'kind.'],
];
let checked = 0;
for (const [file, enumName, prefix] of covered) {
  const names = cases(file, enumName);
  if (names.length === 0) problems.push(`no cases read for ${enumName}`);
  for (const name of names) {
    checked++;
    if (!keys.has(prefix + name)) problems.push(`no text for ${enumName}.${name} (expected key ${prefix}${name})`);
  }
  for (const key of keys) {
    if (key.startsWith(prefix) && key.split('.').length === prefix.split('.').length && !names.includes(key.slice(prefix.length))) {
      problems.push(`text ${key} has no case in ${enumName}`);
    }
  }
}
for (const problem of problems) console.log('PROBLEM', problem);
console.log(`strings=${catalog.strings.length} enum cases checked=${checked} problems=${problems.length}`);
process.exit(problems.length ? 1 : 0);
