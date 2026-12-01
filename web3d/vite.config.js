import { defineConfig } from 'vite';
import fs from 'node:fs';
import path from 'node:path';

function loadServicesConfig() {
  const cfgPath = path.resolve(__dirname, '../config/services.cfg');
  let url = '';
  let anonKey = '';
  if (fs.existsSync(cfgPath)) {
    const raw = fs.readFileSync(cfgPath, 'utf8');
    const urlMatch = raw.match(/^url="([^"]*)"/m);
    const keyMatch = raw.match(/^anon_key="([^"]*)"/m);
    if (urlMatch) url = urlMatch[1];
    if (keyMatch) anonKey = keyMatch[1];
  }
  return { url, anonKey };
}

function copyDeployAssetsPlugin() {
  return {
    name: 'copy-deploy-assets',
    closeBundle() {
      const outDir = path.resolve(__dirname, '../build/web');
      const privacySrc = path.resolve(__dirname, '../web/privacy.html');
      if (fs.existsSync(privacySrc)) {
        fs.copyFileSync(privacySrc, path.join(outDir, 'privacy.html'));
      }
      const vercelConfig = {
        $schema: 'https://openapi.vercel.sh/vercel.json',
        headers: [
          {
            source: '/assets/(.*)',
            headers: [{ key: 'Cache-Control', value: 'public, max-age=31536000, immutable' }],
          },
          {
            source: '/(.*)',
            headers: [{ key: 'Cross-Origin-Opener-Policy', value: 'same-origin' }],
          },
          {
            source: '/',
            headers: [{ key: 'Cache-Control', value: 'no-cache' }],
          },
          {
            source: '/index.html',
            headers: [{ key: 'Cache-Control', value: 'no-cache' }],
          },
        ],
      };
      fs.writeFileSync(path.join(outDir, 'vercel.json'), JSON.stringify(vercelConfig, null, 2));
    },
  };
}

export default defineConfig(() => {
  const svc = loadServicesConfig();
  return {
    root: __dirname,
    base: './',
    define: {
      __SUPABASE_URL__: JSON.stringify(svc.url),
      __SUPABASE_ANON_KEY__: JSON.stringify(svc.anonKey),
    },
    build: {
      outDir: path.resolve(__dirname, '../build/web'),
      emptyOutDir: true,
      sourcemap: false,
      target: 'es2020',
      rollupOptions: {
        output: {
          manualChunks(id) {
            if (id.includes('node_modules/three/examples') || id.includes('node_modules\\three\\examples')) {
              return 'three-postfx';
            }
            if (id.includes('node_modules/three') || id.includes('node_modules\\three')) {
              return 'three-vendor';
            }
          },
        },
      },
    },
    plugins: [copyDeployAssetsPlugin()],
  };
});
