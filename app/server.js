// ---------------------------------------------------------------------------
// server.js - FitTrack web server
//
// Uses Node's built-in "http" module, so there are NO npm dependencies.
// That is deliberate: Azure App Service (and Elastic Beanstalk / App Engine)
// can run the zip as-is, with no `npm install` step at deploy time.
//
// Routes:
//   GET  /                 -> static frontend (public/)
//   GET  /api/health       -> health check (used by cloud load balancers/probes)
//   POST /api/plan         -> JSON body in, calorie targets + workout plan out
//
// Environment variables (set by Terraform as App Settings):
//   PORT         - port to listen on (App Service sets this automatically)
//   ENVIRONMENT  - "dev" or "prod", shown in the footer so you can tell
//                  which deployment you're looking at
// ---------------------------------------------------------------------------

const http = require("node:http");
const fs = require("node:fs");
const path = require("node:path");
const { calculate, validate } = require("./lib/calculator");
const { buildPlan, validatePlanInput } = require("./lib/exercisePlans");

const PORT = process.env.PORT || 3000;
const ENVIRONMENT = process.env.ENVIRONMENT || "local";
const PUBLIC_DIR = path.join(__dirname, "public");

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
  ".json": "application/json",
};

function sendJson(res, status, data) {
  res.writeHead(status, { "Content-Type": "application/json", "Cache-Control": "no-store" });
  res.end(JSON.stringify(data));
}

// Read a JSON request body, with a 10 KB size limit to block abuse.
function readJson(req) {
  return new Promise((resolve, reject) => {
    let body = "";
    req.on("data", (chunk) => {
      body += chunk;
      if (body.length > 10_000) {
        reject(new Error("Request body too large"));
        req.destroy();
      }
    });
    req.on("end", () => {
      try {
        resolve(JSON.parse(body || "{}"));
      } catch {
        reject(new Error("Invalid JSON"));
      }
    });
    req.on("error", reject);
  });
}

function serveStatic(req, res) {
  const urlPath = decodeURIComponent(new URL(req.url, "http://x").pathname);
  const filePath = path.normalize(path.join(PUBLIC_DIR, urlPath === "/" ? "index.html" : urlPath));

  // Security: block path traversal like /../../etc/passwd
  if (!filePath.startsWith(PUBLIC_DIR)) {
    res.writeHead(403);
    return res.end("Forbidden");
  }

  fs.readFile(filePath, (err, data) => {
    if (err) {
      res.writeHead(404, { "Content-Type": "text/plain" });
      return res.end("Not found");
    }
    res.writeHead(200, { "Content-Type": MIME[path.extname(filePath)] || "application/octet-stream" });
    res.end(data);
  });
}

const server = http.createServer(async (req, res) => {
  const { pathname } = new URL(req.url, "http://x");

  if (req.method === "GET" && pathname === "/api/health") {
    return sendJson(res, 200, { status: "ok", environment: ENVIRONMENT, time: new Date().toISOString() });
  }

  if (req.method === "GET" && pathname === "/api/config") {
    return sendJson(res, 200, { environment: ENVIRONMENT });
  }

  if (pathname === "/api/plan") {
    if (req.method !== "POST") return sendJson(res, 405, { errors: ["Use POST"] });
    try {
      const input = await readJson(req);
      const errors = [...validate(input), ...validatePlanInput(input)];
      if (errors.length) return sendJson(res, 400, { errors });

      return sendJson(res, 200, {
        nutrition: calculate(input),
        workout: buildPlan(input),
      });
    } catch (e) {
      return sendJson(res, 400, { errors: [e.message] });
    }
  }

  if (req.method === "GET") return serveStatic(req, res);

  sendJson(res, 404, { errors: ["Not found"] });
});

server.listen(PORT, () => {
  console.log(`FitTrack running on port ${PORT} (environment: ${ENVIRONMENT})`);
});
