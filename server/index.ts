import express from "express";
import cors from "cors";
import multer from "multer";
import fs from "node:fs";
import path from "node:path";
import { spawn } from "node:child_process";

const app = express();
const PORT = Number(process.env.API_PORT || 4100);
const ROOT = process.cwd();
const PROJECTS_DIR = path.join(ROOT, "projects");
const PUBLIC_DIR = path.join(ROOT, "public");
const OUT_DIR = path.join(ROOT, "out");

fs.mkdirSync(PROJECTS_DIR, { recursive: true });
fs.mkdirSync(path.join(PUBLIC_DIR, "broll"), { recursive: true });
fs.mkdirSync(path.join(PUBLIC_DIR, "audio"), { recursive: true });
fs.mkdirSync(OUT_DIR, { recursive: true });

app.use(cors());
app.use(express.json({ limit: "10mb" }));

const storage = multer.diskStorage({
  destination: (req, _file, cb) => {
    const folder = req.query.kind === "audio" ? "audio" : "broll";
    const dest = path.join(PUBLIC_DIR, folder);
    fs.mkdirSync(dest, { recursive: true });
    cb(null, dest);
  },
  filename: (_req, file, cb) => {
    const safe = file.originalname.replace(/[^a-zA-Z0-9._-]/g, "_");
    cb(null, `${Date.now()}_${safe}`);
  },
});
const upload = multer({ storage });

app.get("/api/projects", (_req, res) => {
  const files = fs
    .readdirSync(PROJECTS_DIR)
    .filter((f) => f.endsWith(".json"))
    .map((f) => f.replace(/\.json$/, ""));
  res.json({ projects: files });
});

app.get("/api/projects/:id", (req, res) => {
  const safeId = req.params.id.replace(/[^a-zA-Z0-9_-]/g, "");
  const filePath = path.join(PROJECTS_DIR, `${safeId}.json`);
  if (!fs.existsSync(filePath)) {
    res.status(404).json({ error: "Project not found" });
    return;
  }
  const data = JSON.parse(fs.readFileSync(filePath, "utf-8"));
  res.json(data);
});

app.put("/api/projects/:id", (req, res) => {
  const safeId = req.params.id.replace(/[^a-zA-Z0-9_-]/g, "");
  const filePath = path.join(PROJECTS_DIR, `${safeId}.json`);
  fs.writeFileSync(filePath, JSON.stringify(req.body, null, 2), "utf-8");
  res.json({ ok: true, id: safeId });
});

app.get("/api/media", (_req, res) => {
  const listFiles = (sub: string) => {
    const dir = path.join(PUBLIC_DIR, sub);
    if (!fs.existsSync(dir)) return [];
    const results: string[] = [];
    const walk = (curr: string, prefix: string) => {
      for (const entry of fs.readdirSync(curr, { withFileTypes: true })) {
        if (entry.name.startsWith(".")) continue;
        const rel = prefix ? `${prefix}/${entry.name}` : entry.name;
        if (entry.isDirectory()) walk(path.join(curr, entry.name), rel);
        else results.push(`${sub}/${rel}`);
      }
    };
    walk(dir, "");
    return results.sort();
  };

  res.json({
    broll: listFiles("broll"),
    audio: listFiles("audio"),
  });
});

app.post("/api/upload", upload.single("file"), (req, res) => {
  if (!req.file) {
    res.status(400).json({ error: "No file uploaded" });
    return;
  }
  const folder = req.query.kind === "audio" ? "audio" : "broll";
  res.json({ ok: true, src: `${folder}/${req.file.filename}` });
});

app.post("/api/render/:id", (req, res) => {
  const safeId = req.params.id.replace(/[^a-zA-Z0-9_-]/g, "");
  const projPath = path.join(PROJECTS_DIR, `${safeId}.json`);
  if (!fs.existsSync(projPath)) {
    res.status(404).json({ error: "Project not found" });
    return;
  }
  const outPath = path.join(OUT_DIR, `${safeId}.mp4`);
  const child = spawn("npx", ["remotion", "render", "src/remotion/index.ts", "PressCut", outPath], {
    cwd: ROOT,
    stdio: "pipe",
  });

  let stderr = "";
  child.stderr.on("data", (d) => {
    stderr += d.toString();
  });
  child.on("close", (code) => {
    if (code === 0) {
      res.json({ ok: true, output: `out/${safeId}.mp4` });
    } else {
      res.status(500).json({ ok: false, error: stderr.slice(-800) });
    }
  });
});

app.listen(PORT, () => {
  console.log(`[PressCut API] http://localhost:${PORT}`);
});
