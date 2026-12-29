// Build an independent snapshot of React's answers for the Zig comparison.
// Props remain opaque. WeakMap handles make lost or swapped identities observable.
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import react1927 from "react-1927";
import react1930 from "react-1930";
import react1931 from "react-1931";

const examples = readFileSync(new URL("./markdown.jsonl", import.meta.url), "utf8")
  .trimEnd().split("\n").map(line => JSON.parse(line));
assert.equal(examples.length, 8);
const button = { type: "ui/Button" };
const mermaid = { type: "code", props: { className: "language-mermaid", children: "graph LR\n" } };
const inputs = [
  ...examples, mermaid, [mermaid], button, { type: "button" }, [button], "button",
  { type: "#fragment", props: { children: button } }, { type: "span" },
  true, false, undefined, "", 0, -7.5, [], [[]], [null, undefined, false, true],
  Array.from({ length: 1300 }, (_, i) => i % 17 ? { type: "li" } : [button]),
  Array(64).fill(0).reduce(node => [node], button),
];
for (const key of [undefined, "", 0, -42, "=:", "a/b//c", ".$:=:", "雪🧭", "\u0000"]) {
  for (const type of ["summary", "em", "ui/Button", "#fragment"]) {
    const child = { type, key, props: { children: ["A", { type: "b" }] } };
    inputs.push(child, [child, child], [false, [null, [child, 0, ""], true], child]);
  }
}

function snapshot(R, input) {
  function Button() { throw new Error("Components must remain opaque"); }
  const ids = new WeakMap();
  let nextId = 0;

  function create(v) {
    if (Array.isArray(v)) return v.map(create);
    if (v == null || typeof v !== "object") return v;
    const type = v.type === "#fragment" ? R.Fragment : v.type === "ui/Button" ? Button : v.type;
    const props = { ...v.props, key: v.key };
    if ("children" in props) props.children = create(props.children);
    const element = R.createElement(type, props);
    ids.set(element.props, nextId++);
    return element;
  }

  function encode(v) {
    if (Array.isArray(v)) return { array: v.map(encode) };
    if (v == null) return { empty: {} };
    if (!R.isValidElement(v)) return { [typeof v === "string" ? "text" : typeof v]: v };
    const tag = v.type === R.Fragment ? "#fragment" : v.type === Button ? "ui/Button" : v.type;
    assert(ids.has(v.props), "React dropped the original props");
    return { element: { id: ids.get(v.props), tag, key: v.key } };
  }

  const root = create(input);
  const source = encode(root);
  const valid = R.isValidElement(root);
  if (valid) assert.equal(R.Children.only(root), root);
  else assert.throws(() => R.Children.only(root));
  const count = R.Children.count(root);
  const items = R.Children.toArray(root);
  const first = items.map(encode);
  const again = R.Children.toArray(items).map(encode);
  assert.deepEqual(encode(root), source);
  return { source, valid, count, first, again };
}

const references = [[react1930, "19.3.0"], [react1931, "19.3.1"], [react1927, "19.2.7"]];
let expected;
for (const [react, version] of references) {
  assert.equal(react.version, version);
  const results = inputs.map(input => snapshot(react, input));
  if (expected) assert.deepEqual(results, expected, "React versions disagree");
  expected = results;
  console.log("React", version, "checked", results.length, "inputs");
}
writeFileSync(new URL("./node_modules/children.jsonl", import.meta.url),
  expected.map(row => JSON.stringify(row)).join("\n") + "\n");
