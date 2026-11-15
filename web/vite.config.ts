import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import { viteSingleFile } from "vite-plugin-singlefile";

// The built dist/index.html is fully self-contained (JS/CSS inlined) so the
// OCaml dune rule in ../lib can embed it into the binary as a single string.
export default defineConfig({
  plugins: [react(), viteSingleFile()],
  server: {
    proxy: {
      "/api": "http://127.0.0.1:8080",
    },
  },
});
