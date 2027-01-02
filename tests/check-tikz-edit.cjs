const assert = require("node:assert/strict");
const fs = require("node:fs/promises");
const path = require("node:path");
const { createRequire } = require("node:module");
const { setTimeout: wait } = require("node:timers/promises");
const editor = createRequire(path.resolve("package.json"));
editor("./test/setup.js");
const { app } = editor("electron");
const TikzEdit = editor("./source/app/service-providers/commands/tikz-edit").default;

async function check(root, dataDir) {
  const figuresDir = path.join(root, "figures");
  const visualEditorCommand = path.join(root, "record-editor");
  const output = visualEditorCommand + ".args";
  await fs.symlink(dataDir, path.join(app.getPath("home"), ".pandoc"));
  await fs.writeFile(visualEditorCommand, [
    "#!/bin/sh",
    'printf "%s\\n" "$@" > "$0.tmp" && mv "$0.tmp" "$0.args"',
    "",
  ].join("\n"), { mode: 0o755 });
  const tikz = { figuresDir, dataDir, visualEditorCommand };
  const command = new TikzEdit({ config: { get: () => ({ tikz }) } });
  const docPath = path.join(root, "main.md");
  const source = "\\input{diagram.tikz}";
  const local = path.join(root, "diagram.tikz");
  const central = path.join(figuresDir, "diagram.tikz");
  async function open(id, expected) {
    assert.deepEqual(await command.open({ id, docPath, source, language: "tikz" }),
      { outcome: "file-opened" });
    const deadline = Date.now() + 5000;
    while (!(await fs.stat(output, {throwIfNoEntry: false})) && Date.now() < deadline) {
      await wait(20);
    }
    const args = (await fs.readFile(output, "utf8")).trimEnd().split("\n");
    assert.deepEqual(args.slice(-3), ["--resources", path.dirname(expected), expected]);
    await fs.rename(output, output + "." + id);
  }
  try {
    await open("near", local);
    await fs.rename(local, local + ".removed");
    await open("central", central);
    await fs.rename(local + ".removed", local);
    await open("restored", local);
    await assert.rejects(command.open({ id: "missing", docPath, source: "\\input{absent.tikz}",
      language: "tikz" }), /absent\.tikz/);
  } finally {
    await command.shutdown();
  }
}

check(...process.argv.slice(2)).catch(error => {
  console.error(error);
  process.exitCode = 1;
});
