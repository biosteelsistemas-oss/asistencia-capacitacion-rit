// Genera dist/ con index.html y config.js a partir de las variables de entorno de Vercel.
const fs = require("fs");
fs.mkdirSync("dist", { recursive: true });
// ?v= evita que el navegador use un config.js viejo
fs.writeFileSync("dist/index.html", fs.readFileSync("index.html", "utf8").replace('src="config.js"', `src="config.js?v=${Date.now()}"`));
const cfg = { SUPABASE_URL: process.env.SUPABASE_URL || "", SUPABASE_ANON_KEY: process.env.SUPABASE_ANON_KEY || "" };
fs.writeFileSync("dist/config.js", "window.APP_CONFIG = " + JSON.stringify(cfg) + ";\n");
console.log("config.js:", cfg.SUPABASE_URL ? "con Supabase" : "SIN variables de Supabase");
