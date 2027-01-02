// The editor's rule engine: tools/model/zmodel.py (the board model's own rules) running in Pyodide,
// off the main thread so drawing stays smooth. assist.py is the bridge (lenient compile, smoothing).
let py = null;

async function fetchFirst(urls) {
  for (const u of urls) {
    try { const r = await fetch(u + (self.location.search || ""), { cache: "no-cache" }); if (r.ok) return await r.text(); } catch (e) { /* next */ }
  }
  throw new Error("can't load " + urls.join(" or "));
}

async function boot(pyodideUrl) {
  importScripts(pyodideUrl + "pyodide.js");
  py = await loadPyodide({ indexURL: pyodideUrl });
  // zmodel.py sits next to the editor on the site, and in ../model/ in the repo
  const [zm, assist] = await Promise.all([fetchFirst(["zmodel.py", "../model/zmodel.py"]), fetchFirst(["assist.py"])]);
  py.FS.mkdirTree("/zinc");
  py.FS.writeFile("/zinc/zmodel.py", zm);
  py.FS.writeFile("/zinc/assist.py", assist);
  // zmodel imports yaml only for its command line; the editor hands it parsed descriptions
  py.runPython("import sys, types, json\nsys.modules.setdefault('yaml', types.ModuleType('yaml'))\nsys.path.insert(0, '/zinc')\nimport assist");
  return JSON.parse(py.runPython("json.dumps(assist.constants())"));
}

onmessage = async (ev) => {
  const m = ev.data;
  try {
    if (m.type === "boot") {
      const constants = await boot(m.pyodideUrl);
      postMessage({ type: "ready", constants });
    } else if (m.type === "run") {
      py.globals.set("D", JSON.stringify(m.desc));
      const t0 = performance.now();
      const out = JSON.parse(py.runPython("assist.run(D)"));
      out.ms = Math.round(performance.now() - t0);
      postMessage({ type: "result", id: m.id, ...out });
    }
  } catch (e) {
    postMessage({ type: "error", id: m.id, error: String(e && e.message || e) });
  }
};
