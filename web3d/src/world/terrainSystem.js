import * as THREE from 'three';
import { CHUNK_LENGTH_METERS, FUEL_CAN_INTERVAL_METERS, getBiomeAtDistance } from '../config/catalog.js';

const ROAD_HALF_WIDTH = 5.4;
const SHOULDER_HALF_WIDTH = 22.0;

const GRASS_PER_CHUNK = 280;
const ROCK_PER_CHUNK = 68;
const ROAD_BUMPS_PER_CHUNK = 16;
const SHRUB_PER_CHUNK = 24;
const PINE_PER_CHUNK = 16;
const BROAD_PER_CHUNK = 14;

function hash2d(a, b) {
  const s = Math.sin(a * 127.1 + b * 311.7) * 43758.5453123;
  return s - Math.floor(s);
}

/**
 * Lightweight static BufferGeometry merger to avoid importing extra jsm bundle overhead.
 */
function mergeStaticGeos(geos) {
  let totalVerts = 0;
  let totalIndices = 0;
  const nonIndexed = geos.map((g) => (g.index ? g.toNonIndexed() : g.clone()));
  for (const g of nonIndexed) {
    totalVerts += g.attributes.position.count;
    totalIndices += g.attributes.position.count;
  }

  const posArr = new Float32Array(totalVerts * 3);
  const normArr = new Float32Array(totalVerts * 3);
  let offset = 0;

  for (const g of nonIndexed) {
    if (!g.attributes.normal) g.computeVertexNormals();
    const p = g.attributes.position.array;
    const n = g.attributes.normal.array;
    posArr.set(p, offset * 3);
    normArr.set(n, offset * 3);
    offset += g.attributes.position.count;
    g.dispose();
  }

  const out = new THREE.BufferGeometry();
  out.setAttribute('position', new THREE.BufferAttribute(posArr, 3));
  out.setAttribute('normal', new THREE.BufferAttribute(normArr, 3));
  return out;
}

export class TerrainSystem {
  constructor(scene) {
    this.scene = scene;
    this.chunks = new Map();
    this.pickups = [];
    this.overheads = [];
    this.obstacles = [];
    this.wheelBumps = [];
    this.currentChunkIdx = 0;
    this.currentBiomeId = 'valley_01';
    this.seed = Math.random() * 1000;
    this.nextFuelZ = FUEL_CAN_INTERVAL_METERS;

    this.uTime = { value: 0 };
    this._texs = [];
    this._geos = [];
    this._mats = [];

    this._proceduralTexs = this._createProceduralTextures();
    this._sharedMats = this._createMaterials();
    this._sharedGeos = this._createSharedGeos();
    this._biomeTerrainMats = this._createBiomeTerrainMaterials();
    this._foliagePool = [];
    this._mountainMaterials = [];
    this.mountainsGroup = this._createHorizonMountains();
    this.cloudsGroup = this._createSkyClouds();
    if (this.scene && this.mountainsGroup) {
      this.scene.add(this.mountainsGroup);
    }
    if (this.scene && this.cloudsGroup) {
      this.scene.add(this.cloudsGroup);
    }

    // Scratch objects for instanced matrix/color assignment
    this._dummy = new THREE.Object3D();
    this._tmpColor = new THREE.Color();
  }

  _trackTex(t) { this._texs.push(t); return t; }
  _trackGeo(g) { this._geos.push(g); return g; }
  _trackMat(m) { this._mats.push(m); return m; }

  _makeCanvasTex(w, h, drawFn, { srgb = true, repeatX = 1, repeatY = 1 } = {}) {
    if (typeof document === 'undefined' || !document.createElement) {
      const data = new Uint8Array([190, 190, 190, 255]);
      const dt = new THREE.DataTexture(data, 1, 1);
      dt.needsUpdate = true;
      return this._trackTex(dt);
    }
    const canvas = document.createElement('canvas');
    canvas.width = w;
    canvas.height = h;
    const ctx = canvas.getContext('2d');
    if (ctx) drawFn(ctx, w, h);
    const tex = new THREE.CanvasTexture(canvas);
    tex.wrapS = THREE.RepeatWrapping;
    tex.wrapT = THREE.RepeatWrapping;
    tex.repeat.set(repeatX, repeatY);
    tex.anisotropy = 4;
    if (srgb) tex.colorSpace = THREE.SRGBColorSpace;
    tex.needsUpdate = true;
    return this._trackTex(tex);
  }

  _createProceduralTextures() {
    // 1. Dirt & Gravel Road (warm soil, compacted longitudinal tire ruts, pebble speckles)
    const dirtMap = this._makeCanvasTex(256, 256, (ctx, w, h) => {
      ctx.fillStyle = '#866142';
      ctx.fillRect(0, 0, w, h);

      // Subtle packed tire wheel ruts at lanes u~0.33 and u~0.67
      for (const laneX of [w * 0.34, w * 0.66]) {
        const g = ctx.createLinearGradient(laneX - 30, 0, laneX + 30, 0);
        g.addColorStop(0, 'rgba(72, 49, 31, 0)');
        g.addColorStop(0.5, 'rgba(68, 45, 28, 0.55)');
        g.addColorStop(1, 'rgba(72, 49, 31, 0)');
        ctx.fillStyle = g;
        ctx.fillRect(laneX - 30, 0, 60, h);
      }

      // Longitudinal soil drag streaks & pebbles
      for (let i = 0; i < 650; i++) {
        const x = hash2d(i, 1) * w;
        const y = hash2d(i, 2) * h;
        const s = 1 + hash2d(i, 3) * 3.5;
        ctx.fillStyle = i % 3 === 0 ? 'rgba(176, 140, 102, 0.38)' : 'rgba(65, 44, 28, 0.36)';
        ctx.fillRect(x, y, s, s * (1 + hash2d(i, 4) * 3.5));
      }
      for (let i = 0; i < 240; i++) {
        const x = hash2d(i, 7) * w;
        const y = hash2d(i, 8) * h;
        const r = 1 + hash2d(i, 9) * 2.2;
        ctx.beginPath();
        ctx.arc(x, y, r, 0, Math.PI * 2);
        ctx.fillStyle = i % 2 === 0 ? 'rgba(205, 185, 160, 0.5)' : 'rgba(58, 45, 35, 0.5)';
        ctx.fill();
      }
    }, { srgb: true });

    const dirtBump = this._makeCanvasTex(256, 256, (ctx, w, h) => {
      ctx.fillStyle = '#888888';
      ctx.fillRect(0, 0, w, h);
      for (const laneX of [w * 0.34, w * 0.66]) {
        const g = ctx.createLinearGradient(laneX - 28, 0, laneX + 28, 0);
        g.addColorStop(0, 'rgba(80,80,80,0)');
        g.addColorStop(0.5, 'rgba(60,60,60,0.65)');
        g.addColorStop(1, 'rgba(80,80,80,0)');
        ctx.fillStyle = g;
        ctx.fillRect(laneX - 28, 0, 56, h);
      }
      for (let i = 0; i < 600; i++) {
        const v = Math.floor(110 + hash2d(i, 12) * 125);
        ctx.fillStyle = `rgb(${v},${v},${v})`;
        ctx.fillRect(hash2d(i, 10) * w, hash2d(i, 11) * h, 2.5, 2.5);
      }
    }, { srgb: false });

    const dirtRough = this._makeCanvasTex(256, 256, (ctx, w, h) => {
      ctx.fillStyle = '#e0e0e0';
      ctx.fillRect(0, 0, w, h);
      for (const laneX of [w * 0.34, w * 0.66]) {
        const g = ctx.createLinearGradient(laneX - 26, 0, laneX + 26, 0);
        g.addColorStop(0, 'rgba(160,160,160,0)');
        g.addColorStop(0.5, 'rgba(155,155,155,0.75)');
        g.addColorStop(1, 'rgba(160,160,160,0)');
        ctx.fillStyle = g;
        ctx.fillRect(laneX - 26, 0, 52, h);
      }
      for (let i = 0; i < 320; i++) {
        const v = Math.floor(185 + hash2d(i, 16) * 65);
        ctx.fillStyle = `rgb(${v},${v},${v})`;
        ctx.fillRect(hash2d(i, 14) * w, hash2d(i, 15) * h, 3, 3);
      }
    }, { srgb: false });

    // 2. Lush Layered Valley Grass, Wildflowers & Organic Moss Noise
    const grassMap = this._makeCanvasTex(256, 256, (ctx, w, h) => {
      ctx.fillStyle = '#439642';
      ctx.fillRect(0, 0, w, h);
      for (let i = 0; i < 950; i++) {
        const x = hash2d(i, 21) * w;
        const y = hash2d(i, 22) * h;
        const choice = i % 4;
        ctx.fillStyle = choice === 0 ? 'rgba(88, 178, 72, 0.45)'
          : choice === 1 ? 'rgba(42, 105, 45, 0.42)'
          : choice === 2 ? 'rgba(116, 156, 68, 0.32)'
          : 'rgba(104, 82, 52, 0.22)';
        ctx.fillRect(x, y, 2 + hash2d(i, 23) * 4, 2 + hash2d(i, 24) * 6);
      }
      // Subtle wildflower petals scattered in meadow texture
      for (let i = 0; i < 42; i++) {
        const fx = hash2d(i, 91) * w;
        const fy = hash2d(i, 92) * h;
        ctx.beginPath();
        ctx.arc(fx, fy, 1.5 + hash2d(i, 93) * 1.4, 0, Math.PI * 2);
        ctx.fillStyle = i % 3 === 0 ? 'rgba(255, 235, 120, 0.72)' : i % 3 === 1 ? 'rgba(255, 255, 255, 0.65)' : 'rgba(206, 160, 245, 0.55)';
        ctx.fill();
      }
    }, { srgb: true });

    const grassRough = this._makeCanvasTex(256, 256, (ctx, w, h) => {
      ctx.fillStyle = '#dadada';
      ctx.fillRect(0, 0, w, h);
      for (let i = 0; i < 400; i++) {
        const v = Math.floor(195 + hash2d(i, 27) * 55);
        ctx.fillStyle = `rgb(${v},${v},${v})`;
        ctx.fillRect(hash2d(i, 25) * w, hash2d(i, 26) * h, 4, 4);
      }
    }, { srgb: false });

    // 3. Oversized Painted Toy Props Textures (Wood grain, Lacquer, Cola Cans, Bolted Red Steel)
    const woodMap = this._makeCanvasTex(256, 256, (ctx, w, h) => {
      ctx.fillStyle = '#c4935a';
      ctx.fillRect(0, 0, w, h);
      for (let y = 0; y < h; y += 3) {
        const shade = Math.sin(y * 0.14) * 14 + (hash2d(y, 30) - 0.5) * 18;
        ctx.fillStyle = shade > 0 ? 'rgba(222, 175, 118, 0.35)' : 'rgba(118, 74, 34, 0.38)';
        ctx.fillRect(0, y, w, 2);
      }
      ctx.strokeStyle = 'rgba(84, 52, 24, 0.6)';
      ctx.lineWidth = 10;
      ctx.strokeRect(8, 8, w - 16, h - 16);
    }, { srgb: true });

    const woodBump = this._makeCanvasTex(256, 256, (ctx, w, h) => {
      ctx.fillStyle = '#909090';
      ctx.fillRect(0, 0, w, h);
      for (let y = 0; y < h; y += 3) {
        const v = Math.floor(125 + Math.sin(y * 0.16) * 40);
        ctx.fillStyle = `rgb(${v},${v},${v})`;
        ctx.fillRect(0, y, w, 2);
      }
      ctx.strokeStyle = '#404040';
      ctx.lineWidth = 10;
      ctx.strokeRect(8, 8, w - 16, h - 16);
    }, { srgb: false });

    const makeSodaLabel = (bgHex, stripeHex, word) => this._makeCanvasTex(512, 256, (ctx, w, h) => {
      ctx.fillStyle = bgHex;
      ctx.fillRect(0, 0, w, h);
      ctx.fillStyle = stripeHex;
      ctx.beginPath();
      ctx.moveTo(0, h * 0.62);
      ctx.lineTo(w, h * 0.25);
      ctx.lineTo(w, h * 0.52);
      ctx.lineTo(0, h * 0.88);
      ctx.closePath();
      ctx.fill();

      // Brushed silver top/bottom can rings
      ctx.fillStyle = '#dce3e8';
      ctx.fillRect(0, 0, w, 18);
      ctx.fillRect(0, h - 18, w, 18);

      ctx.fillStyle = '#ffffff';
      ctx.font = 'bold 64px sans-serif';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.fillText(word, w * 0.5, h * 0.45);
      for (let i = 0; i < 40; i++) {
        ctx.beginPath();
        ctx.arc(hash2d(i, 41) * w, hash2d(i, 42) * h, 2 + hash2d(i, 43) * 5, 0, Math.PI * 2);
        ctx.fillStyle = 'rgba(255,255,255,0.28)';
        ctx.fill();
      }
    }, { srgb: true });

    const sodaRedMap = makeSodaLabel('#c62828', '#ffca28', 'TINY COLA');
    const sodaBlueMap = makeSodaLabel('#1565c0', '#00e5ff', 'TURBO MAX');

    const steelMap = this._makeCanvasTex(256, 256, (ctx, w, h) => {
      ctx.fillStyle = '#b71c1c';
      ctx.fillRect(0, 0, w, h);
      ctx.fillStyle = '#8e1111';
      ctx.fillRect(0, 0, w, 18);
      ctx.fillRect(0, h - 18, w, 18);
      // Bolted girder rivets
      for (let x = 20; x < w; x += 36) {
        for (const y of [28, h - 28]) {
          ctx.beginPath();
          ctx.arc(x, y, 5, 0, Math.PI * 2);
          ctx.fillStyle = '#e0e0e0';
          ctx.fill();
        }
      }
    }, { srgb: true, repeatX: 2, repeatY: 1 });

    const steelBump = this._makeCanvasTex(256, 256, (ctx, w, h) => {
      ctx.fillStyle = '#7a7a7a';
      ctx.fillRect(0, 0, w, h);
      for (let x = 20; x < w; x += 36) {
        for (const y of [28, h - 28]) {
          ctx.beginPath();
          ctx.arc(x, y, 6, 0, Math.PI * 2);
          ctx.fillStyle = '#ffffff';
          ctx.fill();
        }
      }
    }, { srgb: false, repeatX: 2, repeatY: 1 });

    const hazardMap = this._makeCanvasTex(256, 64, (ctx, w, h) => {
      ctx.fillStyle = '#ffb300';
      ctx.fillRect(0, 0, w, h);
      ctx.fillStyle = '#181818';
      for (let x = -64; x < w + 64; x += 36) {
        ctx.beginPath();
        ctx.moveTo(x, 0);
        ctx.lineTo(x + 18, 0);
        ctx.lineTo(x - 14, h);
        ctx.lineTo(x - 32, h);
        ctx.closePath();
        ctx.fill();
      }
    }, { srgb: true, repeatX: 4, repeatY: 1 });

    // 7b. Stylized high-contrast roadside billboard for Toxa Ai Studio
    const toxaSignMap = this._makeCanvasTex(512, 256, (ctx, w, h) => {
      const bg = ctx.createLinearGradient(0, 0, w, h);
      bg.addColorStop(0, '#0b1426');
      bg.addColorStop(0.55, '#132444');
      bg.addColorStop(1, '#1d1838');
      ctx.fillStyle = bg;
      ctx.fillRect(0, 0, w, h);

      // Subtle glowing grid lines
      ctx.strokeStyle = 'rgba(0, 229, 255, 0.14)';
      ctx.lineWidth = 2;
      for (let gx = 32; gx < w; gx += 48) {
        ctx.beginPath();
        ctx.moveTo(gx, 18);
        ctx.lineTo(gx, h - 18);
        ctx.stroke();
      }
      for (let gy = 32; gy < h; gy += 48) {
        ctx.beginPath();
        ctx.moveTo(18, gy);
        ctx.lineTo(w - 18, gy);
        ctx.stroke();
      }

      // Outer neon cyan frame + amber corner accents
      ctx.strokeStyle = '#00e5ff';
      ctx.lineWidth = 10;
      ctx.strokeRect(10, 10, w - 20, h - 20);
      ctx.strokeStyle = '#ffb300';
      ctx.lineWidth = 5;
      ctx.strokeRect(22, 22, w - 44, h - 44);

      // Brand header pill
      ctx.fillStyle = 'rgba(0, 229, 255, 0.18)';
      ctx.fillRect(w * 0.25, 34, w * 0.5, 34);
      ctx.fillStyle = '#00e5ff';
      ctx.font = 'bold 20px Arial, sans-serif';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.fillText('NEXT-GEN DIGITAL CREATIONS', w * 0.5, 52);

      // Main brand wordmark
      ctx.shadowColor = 'rgba(0, 229, 255, 0.85)';
      ctx.shadowBlur = 16;
      ctx.fillStyle = '#ffffff';
      ctx.font = 'bold 54px Arial, sans-serif';
      ctx.fillText('Toxa Ai Studio', w * 0.5, 134);
      ctx.shadowBlur = 0;

      // Accent underline + tagline
      const bar = ctx.createLinearGradient(80, 0, w - 80, 0);
      bar.addColorStop(0, '#00e5ff');
      bar.addColorStop(0.5, '#ffb300');
      bar.addColorStop(1, '#ff4081');
      ctx.fillStyle = bar;
      ctx.fillRect(88, 174, w - 176, 6);

      ctx.fillStyle = '#ffd54f';
      ctx.font = 'bold 22px Arial, sans-serif';
      ctx.fillText('AI  •  3D GAMES  •  WEB APPS', w * 0.5, 204);
    }, { srgb: true, repeatX: 1, repeatY: 1 });
    toxaSignMap.wrapS = THREE.ClampToEdgeWrapping;
    toxaSignMap.wrapT = THREE.ClampToEdgeWrapping;

    return {
      dirtMap, dirtBump, dirtRough,
      grassMap, grassRough,
      woodMap, woodBump,
      sodaRedMap, sodaBlueMap,
      steelMap, steelBump, hazardMap,
      toxaSignMap,
    };
  }

  _createMaterials() {
    const t = this._proceduralTexs;
    const grassBladeMat = this._trackMat(new THREE.MeshStandardMaterial({
      color: '#ffffff',
      roughness: 0.78,
      side: THREE.DoubleSide,
    }));
    grassBladeMat.onBeforeCompile = (shader) => {
      shader.uniforms.uTime = this.uTime;
      shader.vertexShader = shader.vertexShader
        .replace('#include <common>', '#include <common>\nuniform float uTime;')
        .replace(
          '#include <begin_vertex>',
          `#include <begin_vertex>
          #ifdef USE_INSTANCING
            float bladeH = max(0.0, position.y);
            float instPhase = instanceMatrix[3][0] * 0.45 + instanceMatrix[3][2] * 0.35;
            float sway = sin(uTime * 2.6 + instPhase) * 0.14 + cos(uTime * 1.4 + instPhase * 0.5) * 0.05;
            transformed.x += sway * bladeH * bladeH;
            transformed.z += sway * 0.45 * bladeH * bladeH;
          #endif`
        );
    };
    grassBladeMat.customProgramCacheKey = () => 'wind-grass-v1';

    return {
      coin: this._trackMat(new THREE.MeshStandardMaterial({ color: '#ffca28', metalness: 0.84, roughness: 0.18, emissive: '#ff9100', emissiveIntensity: 0.45 })),
      fuel: this._trackMat(new THREE.MeshStandardMaterial({ color: '#e53935', metalness: 0.32, roughness: 0.35, emissive: '#b71c1c', emissiveIntensity: 0.22 })),
      capGold: this._trackMat(new THREE.MeshStandardMaterial({ map: t.woodMap, bumpMap: t.woodBump, bumpScale: 0.02, color: '#ffd54f', roughness: 0.55 })),
      wood: this._trackMat(new THREE.MeshStandardMaterial({ map: t.woodMap, bumpMap: t.woodBump, bumpScale: 0.02, roughness: 0.65 })),
      woodDark: this._trackMat(new THREE.MeshStandardMaterial({ map: t.woodMap, bumpMap: t.woodBump, bumpScale: 0.02, color: '#7a5842', roughness: 0.72 })),
      pencilLacquer: this._trackMat(new THREE.MeshStandardMaterial({ color: '#ff9800', roughness: 0.32, metalness: 0.1 })),
      pencilWood: this._trackMat(new THREE.MeshStandardMaterial({ color: '#e8c28d', roughness: 0.72 })),
      pencilEraser: this._trackMat(new THREE.MeshStandardMaterial({ color: '#f06292', roughness: 0.85 })),
      pencilGraphite: this._trackMat(new THREE.MeshStandardMaterial({ color: '#212121', metalness: 0.35, roughness: 0.4 })),
      sodaRed: this._trackMat(new THREE.MeshStandardMaterial({ map: t.sodaRedMap, metalness: 0.72, roughness: 0.24 })),
      sodaBlue: this._trackMat(new THREE.MeshStandardMaterial({ map: t.sodaBlueMap, metalness: 0.72, roughness: 0.24 })),
      aluminum: this._trackMat(new THREE.MeshStandardMaterial({ color: '#e2e8ed', metalness: 0.85, roughness: 0.22 })),
      cactus: this._trackMat(new THREE.MeshStandardMaterial({ color: '#2e7d32', roughness: 0.74 })),
      iceCrystal: this._trackMat(new THREE.MeshStandardMaterial({ color: '#80deea', metalness: 0.25, roughness: 0.14, transparent: true, opacity: 0.88 })),
      steelRed: this._trackMat(new THREE.MeshStandardMaterial({ map: t.steelMap, bumpMap: t.steelBump, bumpScale: 0.02, metalness: 0.62, roughness: 0.38 })),
      hazard: this._trackMat(new THREE.MeshStandardMaterial({ map: t.hazardMap, roughness: 0.5 })),
      concrete: this._trackMat(new THREE.MeshStandardMaterial({ color: '#546e7a', roughness: 0.9 })),
      grassBlade: grassBladeMat,
      rock: this._trackMat(new THREE.MeshStandardMaterial({ color: '#ffffff', roughness: 0.88, metalness: 0.06 })),
      treeCanopy: this._trackMat(new THREE.MeshStandardMaterial({ color: '#ffffff', roughness: 0.82 })),
      treeTrunk: this._trackMat(new THREE.MeshStandardMaterial({ map: t.woodMap, color: '#6d4c41', roughness: 0.88 })),
      shrub: this._trackMat(new THREE.MeshStandardMaterial({ color: '#ffffff', roughness: 0.84 })),
      cloud: this._trackMat(new THREE.MeshStandardMaterial({ color: '#ffffff', roughness: 0.96, metalness: 0.0, emissive: '#e8f4ff', emissiveIntensity: 0.12 })),
      toxaSign: this._trackMat(new THREE.MeshStandardMaterial({
        map: t.toxaSignMap,
        emissiveMap: t.toxaSignMap,
        emissive: '#ffffff',
        emissiveIntensity: 0.42,
        roughness: 0.35,
        metalness: 0.12,
      })),
      signFrame: this._trackMat(new THREE.MeshStandardMaterial({ color: '#1b263b', metalness: 0.65, roughness: 0.35 })),
      signPole: this._trackMat(new THREE.MeshStandardMaterial({ color: '#cfd8dc', metalness: 0.78, roughness: 0.28 })),
    };
  }

  _createBiomeTerrainMaterials() {
    const t = this._proceduralTexs;
    const defs = {
      valley: { roadTint: '#ffffff', shoulderTint: '#ffffff' },
      desert: { roadTint: '#c89b6e', shoulderTint: '#e9c372' },
      arctic: { roadTint: '#a8cbe0', shoulderTint: '#eef9ff' },
    };

    const mats = {};
    for (const [id, cfg] of Object.entries(defs)) {
      const mat = this._trackMat(new THREE.MeshStandardMaterial({
        map: t.dirtMap,
        bumpMap: t.dirtBump,
        bumpScale: 0.055,
        roughnessMap: t.dirtRough,
        roughness: 0.92,
        metalness: 0.04,
        vertexColors: true,
      }));
      mat.onBeforeCompile = (shader) => {
        shader.uniforms.uGrassMap = { value: t.grassMap };
        shader.uniforms.uGrassRough = { value: t.grassRough };
        shader.uniforms.uRoadTint = { value: new THREE.Color(cfg.roadTint) };
        shader.uniforms.uShoulderTint = { value: new THREE.Color(cfg.shoulderTint) };

        shader.vertexShader = shader.vertexShader
          .replace('#include <common>', '#include <common>\nattribute float aRoadMask;\nvarying float vRoadMask;')
          .replace('#include <begin_vertex>', '#include <begin_vertex>\nvRoadMask = aRoadMask;');

        shader.fragmentShader = shader.fragmentShader
          .replace(
            '#include <common>',
            '#include <common>\nuniform sampler2D uGrassMap;\nuniform sampler2D uGrassRough;\nuniform vec3 uRoadTint;\nuniform vec3 uShoulderTint;\nvarying float vRoadMask;'
          )
          .replace(
            'diffuseColor *= sampledDiffuseColor;',
            `vec4 grassSample = texture2D( uGrassMap, vMapUv * 1.45 );
            vec3 roadCol = sampledDiffuseColor.rgb * uRoadTint;
            vec3 shoulderCol = grassSample.rgb * uShoulderTint;
            float organicMask = smoothstep(0.06, 0.94, vRoadMask + (grassSample.g - 0.5) * 0.18);
            diffuseColor.rgb *= mix(shoulderCol, roadCol, organicMask);`
          )
          .replace(
            'roughnessFactor *= texelRoughness.g;',
            `float grassR = texture2D( uGrassRough, vRoughnessMapUv * 1.45 ).g;
            roughnessFactor *= mix(grassR, texelRoughness.g, vRoadMask);`
          );
      };
      mat.customProgramCacheKey = () => `terrain-splat-${id}`;
      mats[id] = mat;
    }
    return mats;
  }

  _createSharedGeos() {
    // Tapered organic 5-blade stylized meadow grass tuft with root at y = 0
    const makeTaperedBlade = (w, h, rotY, leanX, offX, offZ) => {
      const g = new THREE.PlaneGeometry(w, h, 1, 2);
      const pos = g.attributes.position;
      for (let vi = 0; vi < pos.count; vi++) {
        const y = pos.getY(vi) + h * 0.5; // 0 .. h
        const t = y / h;
        const taper = 1.0 - t * 0.88;
        pos.setX(vi, pos.getX(vi) * taper + t * t * leanX);
        pos.setY(vi, y);
      }
      g.computeVertexNormals();
      g.rotateY(rotY);
      g.translate(offX, 0, offZ);
      return g;
    };
    const b1 = makeTaperedBlade(0.14, 0.56, 0.0, 0.04, 0.0, 0.0);
    const b2 = makeTaperedBlade(0.13, 0.48, Math.PI * 0.4, 0.06, 0.06, -0.04);
    const b3 = makeTaperedBlade(0.12, 0.44, -Math.PI * 0.4, -0.05, -0.06, 0.04);
    const b4 = makeTaperedBlade(0.11, 0.38, Math.PI * 0.78, 0.05, -0.04, -0.05);
    const b5 = makeTaperedBlade(0.11, 0.40, -Math.PI * 0.78, -0.04, 0.05, 0.05);
    const grassTuft = this._trackGeo(mergeStaticGeos([b1, b2, b3, b4, b5]));
    b1.dispose(); b2.dispose(); b3.dispose(); b4.dispose(); b5.dispose();

    // Stylized 3-tier Pine Canopy + Trunk (separate merged geos for distinct colors)
    const p1 = new THREE.ConeGeometry(1.55, 2.2, 7); p1.translate(0, 3.2, 0);
    const p2 = new THREE.ConeGeometry(1.22, 1.9, 7); p2.translate(0, 4.4, 0);
    const p3 = new THREE.ConeGeometry(0.82, 1.6, 7); p3.translate(0, 5.5, 0);
    const pineCanopy = this._trackGeo(mergeStaticGeos([p1, p2, p3]));
    p1.dispose(); p2.dispose(); p3.dispose();

    // Rounded Broadleaf Canopy cluster
    const c1 = new THREE.IcosahedronGeometry(1.45, 1); c1.translate(0, 4.0, 0);
    const c2 = new THREE.IcosahedronGeometry(1.05, 1); c2.translate(0.7, 3.5, 0.45);
    const c3 = new THREE.IcosahedronGeometry(0.95, 1); c3.translate(-0.65, 3.6, -0.35);
    const broadCanopy = this._trackGeo(mergeStaticGeos([c1, c2, c3]));
    c1.dispose(); c2.dispose(); c3.dispose();

    const treeTrunk = this._trackGeo(new THREE.CylinderGeometry(0.24, 0.38, 2.6, 7));
    treeTrunk.translate(0, 1.3, 0);

    // Multi-puff roadside shrub bush (root at y = 0)
    const sb1 = new THREE.IcosahedronGeometry(0.58, 1); sb1.translate(0, 0.42, 0);
    const sb2 = new THREE.IcosahedronGeometry(0.42, 1); sb2.translate(0.42, 0.32, 0.18);
    const sb3 = new THREE.IcosahedronGeometry(0.40, 1); sb3.translate(-0.38, 0.34, -0.15);
    const shrubBush = this._trackGeo(mergeStaticGeos([sb1, sb2, sb3]));
    sb1.dispose(); sb2.dispose(); sb3.dispose();

    // Multi-puff sky cloud cluster
    const cl1 = new THREE.IcosahedronGeometry(2.6, 1); cl1.scale(1.6, 0.62, 1.15); cl1.translate(0, 0, 0);
    const cl2 = new THREE.IcosahedronGeometry(2.0, 1); cl2.scale(1.3, 0.58, 1.0); cl2.translate(2.4, -0.35, 0.4);
    const cl3 = new THREE.IcosahedronGeometry(1.85, 1); cl3.scale(1.3, 0.56, 1.0); cl3.translate(-2.3, -0.3, -0.35);
    const cl4 = new THREE.IcosahedronGeometry(1.5, 1); cl4.scale(1.2, 0.65, 0.95); cl4.translate(0.4, 0.85, 0.15);
    const cloudCluster = this._trackGeo(mergeStaticGeos([cl1, cl2, cl3, cl4]));
    cl1.dispose(); cl2.dispose(); cl3.dispose(); cl4.dispose();

    return {
      coin: this._trackGeo(new THREE.CylinderGeometry(0.45, 0.45, 0.12, 16)),
      fuel: this._trackGeo(new THREE.BoxGeometry(0.68, 0.84, 0.46)),
      can: this._trackGeo(new THREE.CylinderGeometry(1.15, 1.15, 3.7, 20)),
      canLid: this._trackGeo(new THREE.CylinderGeometry(1.06, 1.15, 0.16, 20)),
      canRimBottom: this._trackGeo(new THREE.CylinderGeometry(1.15, 1.06, 0.16, 20)),
      canTab: this._trackGeo(new THREE.TorusGeometry(0.18, 0.04, 6, 12)),
      block: this._trackGeo(new THREE.BoxGeometry(2.6, 2.6, 2.6)),
      pencilBody: this._trackGeo(new THREE.CylinderGeometry(0.45, 0.45, 3.9, 6)),
      pencilCone: this._trackGeo(new THREE.ConeGeometry(0.45, 0.95, 6)),
      pencilLead: this._trackGeo(new THREE.ConeGeometry(0.14, 0.32, 6)),
      pencilFerrule: this._trackGeo(new THREE.CylinderGeometry(0.46, 0.46, 0.28, 12)),
      pencilEraser: this._trackGeo(new THREE.CylinderGeometry(0.44, 0.44, 0.32, 12)),
      blade: this._trackGeo(new THREE.ConeGeometry(0.42, 3.6, 5)),
      crystal: this._trackGeo(new THREE.ConeGeometry(1.2, 4.8, 6)),
      rock: this._trackGeo(new THREE.DodecahedronGeometry(0.32, 0)),
      grassTuft,
      shrubBush,
      cloudCluster,
      pineCanopy,
      broadCanopy,
      treeTrunk,
      signBoard: this._trackGeo(new THREE.BoxGeometry(4.6, 2.3, 0.22)),
      signFace: this._trackGeo(new THREE.PlaneGeometry(4.36, 2.04)),
      signPole: this._trackGeo(new THREE.CylinderGeometry(0.14, 0.18, 2.6, 10)),
      trussChord: this._trackGeo(new THREE.BoxGeometry(ROAD_HALF_WIDTH * 2.35, 0.24, 1.25)),
      trussStrut: this._trackGeo(new THREE.BoxGeometry(0.16, 1.45, 0.16)),
      trussPost: this._trackGeo(new THREE.BoxGeometry(0.66, 4.5, 0.66)),
      trussFooting: this._trackGeo(new THREE.BoxGeometry(0.82, 0.65, 0.82)),
      hazardBar: this._trackGeo(new THREE.BoxGeometry(ROAD_HALF_WIDTH * 2.15, 0.14, 1.28)),
    };
  }

  _createHorizonMountains() {
    const group = new THREE.Group();
    const buildRidge = (sideX, zStart, zEnd, baseW, minH, maxH, colorHex) => {
      const steps = 26;
      const positions = [];
      const indices = [];
      for (let i = 0; i <= steps; i++) {
        const u = i / steps;
        const z = zStart + u * (zEnd - zStart);
        const h = minH + Math.abs(Math.sin(i * 1.45 + sideX) * Math.cos(i * 0.65)) * (maxH - minH);
        const xBase = sideX;
        const xPeak = sideX + Math.sign(sideX) * baseW * 0.5;
        positions.push(xBase, -8, z);
        positions.push(xPeak, h, z);
      }
      for (let i = 0; i < steps; i++) {
        const a = i * 2;
        const b = a + 1;
        const c = a + 2;
        const d = a + 3;
        if (sideX < 0) indices.push(a, b, c, b, d, c);
        else indices.push(a, c, b, b, c, d);
      }
      const geo = this._trackGeo(new THREE.BufferGeometry());
      geo.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
      geo.setIndex(indices);
      geo.computeVertexNormals();
      const mat = this._trackMat(new THREE.MeshStandardMaterial({
        color: colorHex,
        roughness: 0.96,
        metalness: 0.02,
        side: THREE.DoubleSide,
      }));
      this._mountainMaterials.push(mat);
      return new THREE.Mesh(geo, mat);
    };

    // Flanking mountain ridges + distant forward horizon peaks inside far=240
    group.add(
      buildRidge(-44, -90, 210, 34, 14, 34, '#4b687a'),
      buildRidge(44, -90, 210, 34, 14, 34, '#4b687a'),
      buildRidge(-78, -110, 220, 48, 28, 56, '#3c5568'),
      buildRidge(78, -110, 220, 48, 28, 56, '#3c5568')
    );

    // Distant far-horizon peaks perpendicular along +Z
    const farGeo = this._trackGeo(new THREE.BufferGeometry());
    const fPos = [];
    const fIdx = [];
    for (let i = 0; i <= 22; i++) {
      const u = (i / 22) * 2 - 1;
      const x = u * 135;
      const h = 16 + Math.abs(Math.sin(i * 1.15) * Math.cos(i * 0.42)) * 38;
      fPos.push(x, -10, 198);
      fPos.push(x, h, 206);
    }
    for (let i = 0; i < 22; i++) {
      const a = i * 2;
      fIdx.push(a, a + 1, a + 2, a + 1, a + 3, a + 2);
    }
    farGeo.setAttribute('position', new THREE.Float32BufferAttribute(fPos, 3));
    farGeo.setIndex(fIdx);
    farGeo.computeVertexNormals();
    const farMat = this._trackMat(new THREE.MeshStandardMaterial({ color: '#5c7c92', roughness: 0.98 }));
    this._mountainMaterials.push(farMat);
    group.add(new THREE.Mesh(farGeo, farMat));
    return group;
  }

  _createSkyClouds() {
    const group = new THREE.Group();
    const count = 14;
    for (let i = 0; i < count; i++) {
      const r1 = hash2d(i * 19 + 3, 2.1);
      const r2 = hash2d(i * 19 + 3, 5.7);
      const r3 = hash2d(i * 19 + 3, 8.9);
      const cloud = new THREE.Mesh(this._sharedGeos.cloudCluster, this._sharedMats.cloud);
      const side = i % 2 === 0 ? -1 : 1;
      const baseX = side * (18 + r1 * 88) + (i % 5 === 0 ? -side * 12 : 0);
      const baseY = 27 + r2 * 21;
      const baseZ = -45 + (i / count) * 255;
      const sc = 1.25 + r3 * 1.45;
      cloud.position.set(baseX, baseY, baseZ);
      cloud.scale.set(sc * 1.25, sc * 0.85, sc);
      cloud.rotation.y = (r1 - 0.5) * 0.6;
      cloud.userData = { baseX, baseY, baseZ };
      group.add(cloud);
    }
    return group;
  }

  _acquireFoliageBundle() {
    if (this._foliagePool.length > 0) {
      return this._foliagePool.pop();
    }
    const group = new THREE.Group();
    const g = this._sharedGeos;
    const m = this._sharedMats;

    const grass = new THREE.InstancedMesh(g.grassTuft, m.grassBlade, GRASS_PER_CHUNK);
    grass.receiveShadow = true;
    grass.frustumCulled = false;

    const rocks = new THREE.InstancedMesh(g.rock, m.rock, ROCK_PER_CHUNK);
    rocks.castShadow = true;
    rocks.receiveShadow = true;
    rocks.frustumCulled = false;

    const shrubs = new THREE.InstancedMesh(g.shrubBush, m.shrub, SHRUB_PER_CHUNK);
    shrubs.castShadow = true;
    shrubs.receiveShadow = true;
    shrubs.frustumCulled = false;

    const pineCanopies = new THREE.InstancedMesh(g.pineCanopy, m.treeCanopy, PINE_PER_CHUNK);
    pineCanopies.castShadow = true;
    pineCanopies.receiveShadow = true;
    pineCanopies.frustumCulled = false;

    const pineTrunks = new THREE.InstancedMesh(g.treeTrunk, m.treeTrunk, PINE_PER_CHUNK);
    pineTrunks.castShadow = true;
    pineTrunks.frustumCulled = false;

    const broadCanopies = new THREE.InstancedMesh(g.broadCanopy, m.treeCanopy, BROAD_PER_CHUNK);
    broadCanopies.castShadow = true;
    broadCanopies.receiveShadow = true;
    broadCanopies.frustumCulled = false;

    const broadTrunks = new THREE.InstancedMesh(g.treeTrunk, m.treeTrunk, BROAD_PER_CHUNK);
    broadTrunks.castShadow = true;
    broadTrunks.frustumCulled = false;

    group.add(grass, rocks, shrubs, pineCanopies, pineTrunks, broadCanopies, broadTrunks);
    return { group, grass, rocks, shrubs, pineCanopies, pineTrunks, broadCanopies, broadTrunks };
  }

  _releaseFoliageBundle(bundle) {
    if (!bundle) return;
    if (bundle.group.parent) bundle.group.parent.remove(bundle.group);
    this._foliagePool.push(bundle);
  }

  _populateFoliageBundle(bundle, startZ, chunkIdx, biome) {
    const endZ = startZ + CHUNK_LENGTH_METERS;
    const d = this._dummy;
    const c = this._tmpColor;

    // 1. Dense animated grass clusters along both road shoulders
    for (let i = 0; i < GRASS_PER_CHUNK; i++) {
      const r1 = hash2d(chunkIdx * 97 + i, 1.3);
      const r2 = hash2d(chunkIdx * 97 + i, 2.7);
      const r3 = hash2d(chunkIdx * 97 + i, 3.9);
      const z = startZ + r1 * (endZ - startZ);
      const side = i % 2 === 0 ? -1 : 1;
      const lat = side * (ROAD_HALF_WIDTH + 0.18 + Math.pow(r2, 0.8) * 3.8);
      const x = this.sampleRoadCenterX(z) + lat;
      const y = this.sampleHeight(x, z);

      d.position.set(x, y - 0.04, z);
      d.rotation.set((r3 - 0.5) * 0.16, r2 * Math.PI * 2, (r1 - 0.5) * 0.16);
      const s = 0.65 + r3 * 0.95;
      d.scale.set(s, s * (biome.id === 'desert' ? 0.72 : 1.05), s);
      d.updateMatrix();
      bundle.grass.setMatrixAt(i, d.matrix);

      if (biome.id === 'valley') c.setHSL(0.28 + r3 * 0.06, 0.58, 0.34 + r2 * 0.16);
      else if (biome.id === 'desert') c.setHSL(0.11 + r3 * 0.04, 0.45, 0.44 + r2 * 0.12);
      else c.setHSL(0.54, 0.32, 0.72 + r2 * 0.16);
      bundle.grass.setColorAt(i, c);
    }
    bundle.grass.instanceMatrix.needsUpdate = true;
    if (bundle.grass.instanceColor) bundle.grass.instanceColor.needsUpdate = true;

    // 2. Physical cobble stones across road lanes (individual wheel suspension!) + roadside pebbles
    for (let i = 0; i < ROCK_PER_CHUNK; i++) {
      const r1 = hash2d(chunkIdx * 53 + i, 4.1);
      const r2 = hash2d(chunkIdx * 53 + i, 5.5);
      const r3 = hash2d(chunkIdx * 53 + i, 6.8);
      const z = startZ + r1 * (endZ - startZ);
      const side = i % 2 === 0 ? -1 : 1;
      const onTrack = i < ROAD_BUMPS_PER_CHUNK && z >= 24;
      const lat = onTrack
        ? (r2 * 2 - 1) * (ROAD_HALF_WIDTH - 0.85)
        : side * (ROAD_HALF_WIDTH - 0.25 + r2 * 3.4);
      const x = this.sampleRoadCenterX(z) + lat;
      const y = this.sampleHeight(x, z);

      const sx = onTrack ? 1.35 + r1 * 0.85 : 0.7 + r1 * 1.1;
      const sy = onTrack ? 0.56 + r2 * 0.36 : 0.5 + r2 * 0.75;
      const sz = onTrack ? 1.35 + r3 * 0.85 : 0.7 + r3 * 1.1;

      d.position.set(x, y + (onTrack ? 0.02 : 0.04), z);
      d.rotation.set(onTrack ? (r1 - 0.5) * 0.22 : r1 * Math.PI, r2 * Math.PI, onTrack ? (r3 - 0.5) * 0.22 : r3 * Math.PI);
      d.scale.set(sx, sy, sz);
      d.updateMatrix();
      bundle.rocks.setMatrixAt(i, d.matrix);

      if (onTrack) {
        this.wheelBumps.push({
          chunkIdx,
          x,
          z,
          baseY: y,
          radius: Math.max(sx, sz) * 0.35,
          height: sy * 0.36 + 0.03,
        });
      }

      if (biome.id === 'desert') c.setHex(0xb88655).offsetHSL(0, 0, (r3 - 0.5) * 0.08);
      else if (biome.id === 'arctic') c.setHex(0xb0bec5).offsetHSL(0, 0, (r3 - 0.5) * 0.1);
      else c.setHex(onTrack ? 0x7a746c : 0x788085).offsetHSL(0, 0, (r3 - 0.5) * 0.1);
      bundle.rocks.setColorAt(i, c);
    }
    bundle.rocks.instanceMatrix.needsUpdate = true;
    if (bundle.rocks.instanceColor) bundle.rocks.instanceColor.needsUpdate = true;

    // 2b. Dense roadside leafy bushes & shrubs
    for (let i = 0; i < SHRUB_PER_CHUNK; i++) {
      const r1 = hash2d(chunkIdx * 71 + i, 13.1);
      const r2 = hash2d(chunkIdx * 71 + i, 14.5);
      const r3 = hash2d(chunkIdx * 71 + i, 15.8);
      const z = startZ + r1 * (endZ - startZ);
      const side = i % 2 === 0 ? -1 : 1;
      const lat = side * (ROAD_HALF_WIDTH + 1.45 + r2 * 6.8);
      const x = this.sampleRoadCenterX(z) + lat;
      const y = this.sampleHeight(x, z);
      const sc = biome.id === 'desert' ? (0.45 + r3 * 0.45) : (0.78 + r3 * 0.65);

      d.position.set(x, y - 0.08, z);
      d.rotation.set(0, r2 * Math.PI * 2, 0);
      d.scale.set(sc, sc * 0.92, sc);
      d.updateMatrix();
      bundle.shrubs.setMatrixAt(i, d.matrix);

      if (biome.id === 'valley') c.setHSL(0.27 + r3 * 0.07, 0.56, 0.28 + r2 * 0.14);
      else if (biome.id === 'desert') c.setHSL(0.16 + r3 * 0.04, 0.36, 0.36 + r2 * 0.1);
      else c.setHSL(0.52, 0.30, 0.64 + r2 * 0.14);
      bundle.shrubs.setColorAt(i, c);
    }
    bundle.shrubs.instanceMatrix.needsUpdate = true;
    if (bundle.shrubs.instanceColor) bundle.shrubs.instanceColor.needsUpdate = true;

    // 3. Stylized Pine Trees along mid-ground slopes (outside ±13.5m berm)
    for (let i = 0; i < PINE_PER_CHUNK; i++) {
      const r1 = hash2d(chunkIdx * 37 + i, 7.2);
      const r2 = hash2d(chunkIdx * 37 + i, 8.6);
      const r3 = hash2d(chunkIdx * 37 + i, 9.4);
      const z = startZ + r1 * (endZ - startZ);
      const side = i % 2 === 0 ? -1 : 1;
      const lat = side * (14.4 + r2 * 7.2);
      const x = this.sampleRoadCenterX(z) + lat;
      const y = this.sampleHeight(x, z);
      const sc = biome.id === 'desert' ? 0.001 : (0.85 + r3 * 0.65);

      d.position.set(x, y - 0.25, z);
      d.rotation.set(0, r2 * Math.PI * 2, 0);
      d.scale.set(sc, sc, sc);
      d.updateMatrix();
      bundle.pineCanopies.setMatrixAt(i, d.matrix);
      bundle.pineTrunks.setMatrixAt(i, d.matrix);

      if (biome.id === 'arctic') c.setHSL(0.49, 0.35, 0.44 + r3 * 0.18);
      else c.setHSL(0.35 + r3 * 0.04, 0.55, 0.24 + r2 * 0.1);
      bundle.pineCanopies.setColorAt(i, c);
    }
    bundle.pineCanopies.instanceMatrix.needsUpdate = true;
    bundle.pineTrunks.instanceMatrix.needsUpdate = true;
    if (bundle.pineCanopies.instanceColor) bundle.pineCanopies.instanceColor.needsUpdate = true;

    // 4. Rounded Broadleaf Trees flanking hills
    for (let i = 0; i < BROAD_PER_CHUNK; i++) {
      const r1 = hash2d(chunkIdx * 41 + i, 10.1);
      const r2 = hash2d(chunkIdx * 41 + i, 11.7);
      const r3 = hash2d(chunkIdx * 41 + i, 12.3);
      const z = startZ + r1 * (endZ - startZ);
      const side = i % 2 === 1 ? -1 : 1;
      const lat = side * (14.8 + r2 * 6.8);
      const x = this.sampleRoadCenterX(z) + lat;
      const y = this.sampleHeight(x, z);
      const sc = biome.id === 'desert' ? (0.45 + r3 * 0.35) : (0.78 + r3 * 0.52);

      d.position.set(x, y - 0.25, z);
      d.rotation.set(0, r1 * Math.PI * 2, 0);
      d.scale.set(sc, sc, sc);
      d.updateMatrix();
      bundle.broadCanopies.setMatrixAt(i, d.matrix);
      bundle.broadTrunks.setMatrixAt(i, d.matrix);

      if (biome.id === 'valley') c.setHSL(0.25 + r3 * 0.06, 0.60, 0.32 + r2 * 0.12);
      else if (biome.id === 'desert') c.setHSL(0.14, 0.42, 0.42);
      else c.setHSL(0.53, 0.32, 0.72);
      bundle.broadCanopies.setColorAt(i, c);
    }
    bundle.broadCanopies.instanceMatrix.needsUpdate = true;
    bundle.broadTrunks.instanceMatrix.needsUpdate = true;
    if (bundle.broadCanopies.instanceColor) bundle.broadCanopies.instanceColor.needsUpdate = true;
  }

  reset(seedVal = Math.random() * 1000) {
    this.clear();
    this.seed = seedVal;
    this.currentChunkIdx = 0;
    this.currentBiomeId = 'valley_01';
    this.nextFuelZ = FUEL_CAN_INTERVAL_METERS;
    for (let i = -1; i <= 1; i++) this._spawnChunk(i);
    if (this.mountainsGroup) {
      this.mountainsGroup.position.set(0, 0, 0);
    }
    if (this.cloudsGroup) {
      for (const cloud of this.cloudsGroup.children) {
        cloud.position.set(cloud.userData.baseX, cloud.userData.baseY, cloud.userData.baseZ);
      }
    }
  }

  clear() {
    for (const chunk of this.chunks.values()) this._disposeChunk(chunk);
    this.chunks.clear();
    this.pickups = [];
    this.overheads = [];
    this.obstacles = [];
    this.wheelBumps = [];
  }

  sampleRoadCenterX(z) {
    if (z <= 18) return 0;
    const blend = Math.min(1, (z - 18) / 28);
    return (Math.sin((z + this.seed) * 0.014) * 7.5 + Math.cos((z + this.seed * 0.5) * 0.0055) * 5.2) * blend;
  }

  sampleHeight(x, z) {
    if (z <= 12) return 0;
    const b = Math.min(1, (z - 12) / 73);
    const blend = b * b * (3 - 2 * b);
    const dist = Math.max(0, z);
    let amp = 0.75;
    let freq = 0.036;
    if (dist < 380) {
      const t = dist / 380;
      amp = 0.75 + t * 1.65;
      freq = 0.036 + t * 0.010;
    } else if (dist < 1000) {
      const t = (dist - 380) / 620;
      amp = 2.4 + t * 3.0;
      freq = 0.046 + t * 0.012;
    } else {
      const t = Math.min(1, (dist - 1000) / 1500);
      amp = 5.4 + t * 3.8;
      freq = 0.058 + t * 0.010;
    }

    const macro = Math.sin((z + this.seed) * freq) * amp * 0.68 + Math.cos((z + this.seed * 1.7) * freq * 1.75) * amp * 0.32;
    // Progressive launch ramps past 220m with smooth crests
    let ramp = 0;
    if (dist > 220) {
      const rampScale = Math.min(1, (dist - 220) / 400);
      const phase = z % 125;
      if (phase > 68 && phase <= 88) {
        const u = (phase - 68) / 20;
        ramp = 0.5 * (1 - Math.cos(u * Math.PI)) * amp * 0.36 * rampScale;
      } else if (phase > 88 && phase < 106) {
        const u = (phase - 88) / 18;
        ramp = 0.5 * (1 + Math.cos(u * Math.PI)) * amp * 0.36 * rampScale;
      }
    }

    const cx = this.sampleRoadCenterX(z);
    const lat = x - cx;
    // Lateral ripples/moguls for real left/right independent suspension articulation
    const ripple = Math.sin(z * 0.24) * (lat / ROAD_HALF_WIDTH) * 0.28 * blend;
    // Banked road edges gently cradle vehicle while allowing high-edge drops
    const absLat = Math.abs(lat);
    const bank = absLat > ROAD_HALF_WIDTH ? (absLat - ROAD_HALF_WIDTH) * 0.42 : 0;
    return (macro + ramp) * blend + ripple + bank;
  }

  sampleWheelHeight(x, z) {
    let y = this.sampleHeight(x, z);
    const bumps = this.wheelBumps;
    for (let i = 0, len = bumps.length; i < len; i++) {
      const b = bumps[i];
      const dz = z - b.z;
      if (dz < -b.radius || dz > b.radius) continue;
      const dx = x - b.x;
      if (dx < -b.radius || dx > b.radius) continue;
      const rSq = b.radius * b.radius;
      const dSq = dx * dx + dz * dz;
      if (dSq < rSq) {
        const dome = Math.sqrt(1 - dSq / rSq);
        const bumpY = b.baseY + b.height * dome;
        if (bumpY > y) y = bumpY;
      }
    }
    return y;
  }

  sampleSurfaceNormal(x, z, out = new THREE.Vector3()) {
    const e = 0.35;
    const hL = this.sampleHeight(x - e, z);
    const hR = this.sampleHeight(x + e, z);
    const hB = this.sampleHeight(x, z - e);
    const hF = this.sampleHeight(x, z + e);
    return out.set(hL - hR, 2 * e, hB - hF).normalize();
  }

  updateAroundZ(playerZ) {
    const idx = Math.floor(playerZ / CHUNK_LENGTH_METERS);
    while (idx > this.currentChunkIdx) {
      const oldIdx = this.currentChunkIdx - 1;
      if (this.chunks.has(oldIdx)) {
        this._disposeChunk(this.chunks.get(oldIdx));
        this.chunks.delete(oldIdx);
      }
      this.currentChunkIdx += 1;
      this._spawnChunk(this.currentChunkIdx + 1);
    }

    if (this.mountainsGroup) {
      this.mountainsGroup.position.z = playerZ;
      this.mountainsGroup.position.x = this.sampleRoadCenterX(playerZ) * 0.45;
      const biome = getBiomeAtDistance(Math.max(0, playerZ));
      const mtCol = biome.id === 'desert' ? '#9e6b4d' : biome.id === 'arctic' ? '#6d8ca8' : '#4b687a';
      this._tmpColor.set(mtCol);
      for (const mat of this._mountainMaterials) mat.color.lerp(this._tmpColor, 0.04);
    }

    if (this.cloudsGroup) {
      for (const cloud of this.cloudsGroup.children) {
        while (cloud.position.z < playerZ - 65) cloud.position.z += 260;
      }
    }

    this.pickups = this.pickups.filter((p) => !p.collected && p.chunkIdx >= this.currentChunkIdx - 1);
    this.overheads = this.overheads.filter((o) => o.chunkIdx >= this.currentChunkIdx - 1);
    this.obstacles = this.obstacles.filter((o) => o.chunkIdx >= this.currentChunkIdx - 1);
    this.wheelBumps = this.wheelBumps.filter((b) => b.chunkIdx >= this.currentChunkIdx - 1);
  }

  animatePickups(timeSec) {
    this.uTime.value = timeSec;
    if (this.cloudsGroup) {
      const clouds = this.cloudsGroup.children;
      for (let i = 0; i < clouds.length; i++) {
        const cloud = clouds[i];
        cloud.position.x = cloud.userData.baseX + Math.sin(timeSec * 0.14 + i * 0.9) * 3.8;
        cloud.position.y = cloud.userData.baseY + Math.cos(timeSec * 0.22 + i * 1.3) * 0.45;
      }
    }
    for (const p of this.pickups) {
      if (p.collected) continue;
      p.mesh.rotation.y = timeSec * (p.type === 'coin' ? 2.8 : 1.6);
      p.mesh.position.y = p.baseY + Math.sin(timeSec * 3.5 + p.z) * 0.14;
    }
  }

  _spawnChunk(chunkIdx) {
    const group = new THREE.Group();
    const startZ = chunkIdx * CHUNK_LENGTH_METERS;
    const endZ = startZ + CHUNK_LENGTH_METERS;
    const biome = getBiomeAtDistance(Math.max(0, startZ + CHUNK_LENGTH_METERS * 0.5));
    const mesh = this._buildChunkGeometry(startZ, endZ, biome);
    group.add(mesh);

    let foliageBundle = null;
    if (chunkIdx >= 0) {
      foliageBundle = this._acquireFoliageBundle();
      this._populateFoliageBundle(foliageBundle, startZ, chunkIdx, biome);
      group.add(foliageBundle.group);

      this._populateGiantProps(group, startZ, chunkIdx, biome);
      this._populatePickupsAndArches(group, startZ, endZ, chunkIdx, biome);
    }

    this.scene.add(group);
    this.chunks.set(chunkIdx, { chunkIdx, group, mesh, foliageBundle });
  }

  _buildChunkGeometry(startZ, endZ, biome) {
    const stepsZ = 44;
    const colsX = 14;
    const positions = [];
    const uvs = [];
    const colors = [];
    const roadMasks = [];
    const indices = [];

    for (let iz = 0; iz <= stepsZ; iz++) {
      const z = startZ + (iz / stepsZ) * (endZ - startZ);
      const cx = this.sampleRoadCenterX(z);
      for (let ix = 0; ix <= colsX; ix++) {
        const u = (ix / colsX) * 2 - 1;
        const lat = u * SHOULDER_HALF_WIDTH;
        const x = cx + lat;
        const y = this.sampleHeight(x, z);
        positions.push(x, y, z);
        uvs.push(lat * 0.14 + 0.5, z * 0.14);

        const aLat = Math.abs(lat);
        // Smooth vertex splat weight (1 = dirt road core, 0 = outer grass/shoulder)
        const mask = Math.max(0, Math.min(1, 1 - (aLat - (ROAD_HALF_WIDTH - 1.1)) / 2.0));
        roadMasks.push(mask);

        // Subtle vertex AO darkening on outer slopes & clean white base for PBR textures
        const shade = 0.92 + Math.max(-0.08, Math.min(0.08, y * 0.01));
        colors.push(shade, shade, shade);
      }
    }

    const rowStride = colsX + 1;
    for (let iz = 0; iz < stepsZ; iz++) {
      for (let ix = 0; ix < colsX; ix++) {
        const a = iz * rowStride + ix;
        const b = a + 1;
        const c = a + rowStride;
        const d = c + 1;
        indices.push(a, c, b, b, c, d);
      }
    }

    const geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
    geo.setAttribute('uv', new THREE.Float32BufferAttribute(uvs, 2));
    geo.setAttribute('color', new THREE.Float32BufferAttribute(colors, 3));
    geo.setAttribute('aRoadMask', new THREE.Float32BufferAttribute(roadMasks, 1));
    geo.setIndex(indices);
    geo.computeVertexNormals();

    const mat = this._biomeTerrainMats[biome.id] || this._biomeTerrainMats.valley;
    const mesh = new THREE.Mesh(geo, mat);
    mesh.receiveShadow = true;
    return mesh;
  }

  _populateGiantProps(group, startZ, chunkIdx, biome) {
    // Giant micro-scale objects flanking the track for Tiny Ride toy-world scale
    for (let i = 0; i < 10; i++) {
      const z = startZ + 5 + i * 7.6;
      const side = i % 2 === 0 ? -1 : 1;
      const offset = ROAD_HALF_WIDTH + 2.8 + ((chunkIdx * 7 + i * 3) % 5) * 1.4;
      const x = this.sampleRoadCenterX(z) + side * offset;
      const y = this.sampleHeight(x, z);

      let prop;
      let obsRadius = 0.9;
      let obsHeight = 3.2;
      let obsTag = 'ROADSIDE OBSTACLE';

      // Prominent "Toxa Ai Studio" roadside billboards on alternating left/right shoulders across biomes
      if (i === 1 || i === 6) {
        const signSide = (chunkIdx + (i === 1 ? 0 : 1)) % 2 === 0 ? -1 : 1;
        const signX = this.sampleRoadCenterX(z) + signSide * (ROAD_HALF_WIDTH + 3.15);
        const signY = this.sampleHeight(signX, z);
        prop = new THREE.Group();
        const pole = new THREE.Mesh(this._sharedGeos.signPole, this._sharedMats.signPole);
        pole.position.y = 1.3;
        const board = new THREE.Mesh(this._sharedGeos.signBoard, this._sharedMats.signFrame);
        board.position.y = 3.65;
        const faceFront = new THREE.Mesh(this._sharedGeos.signFace, this._sharedMats.toxaSign);
        faceFront.position.set(0, 3.65, 0.125);
        const faceBack = new THREE.Mesh(this._sharedGeos.signFace, this._sharedMats.toxaSign);
        faceBack.position.set(0, 3.65, -0.125);
        faceBack.rotation.y = Math.PI;
        prop.add(pole, board, faceFront, faceBack);
        prop.position.set(signX, signY, z);
        prop.rotation.y = Math.PI + signSide * 0.24;
        prop.traverse((c) => { if (c.isMesh) { c.castShadow = true; c.receiveShadow = true; } });
        group.add(prop);

        this.obstacles.push({
          chunkIdx,
          kind: 'cylinder',
          x: signX,
          z,
          radius: 0.45,
          halfW: 0.45,
          halfD: 0.45,
          minY: signY - 0.3,
          maxY: signY + 4.8,
          tag: 'TOXA AI BILLBOARD',
        });
        continue;
      }

      if (biome.id === 'valley') {
        if (i % 4 === 0) {
          prop = new THREE.Group();
          const body = new THREE.Mesh(this._sharedGeos.can, i % 8 === 0 ? this._sharedMats.sodaRed : this._sharedMats.sodaBlue);
          body.position.y = 1.9;
          const lid = new THREE.Mesh(this._sharedGeos.canLid, this._sharedMats.aluminum);
          lid.position.y = 3.83;
          const bottomRim = new THREE.Mesh(this._sharedGeos.canRimBottom, this._sharedMats.aluminum);
          bottomRim.position.y = 0.08;
          const tab = new THREE.Mesh(this._sharedGeos.canTab, this._sharedMats.aluminum);
          tab.rotation.x = Math.PI * 0.5;
          tab.position.set(0.25, 3.93, 0);
          prop.add(body, lid, bottomRim, tab);
          prop.rotation.y = (chunkIdx + i) * 0.8;
          obsRadius = 1.15;
          obsHeight = 3.95;
          obsTag = 'GIANT SODA CAN';
        } else if (i % 4 === 1) {
          prop = new THREE.Mesh(this._sharedGeos.block, i % 3 === 0 ? this._sharedMats.wood : this._sharedMats.capGold);
          prop.position.y = 1.2;
          prop.rotation.y = (i * 0.7) % Math.PI;
          obsRadius = 1.45;
          obsHeight = 2.6;
          obsTag = 'WOODEN BLOCK';
        } else if (i % 4 === 2) {
          prop = new THREE.Group();
          const shaft = new THREE.Mesh(this._sharedGeos.pencilBody, this._sharedMats.pencilLacquer);
          const woodCone = new THREE.Mesh(this._sharedGeos.pencilCone, this._sharedMats.pencilWood);
          woodCone.position.y = 2.42;
          const lead = new THREE.Mesh(this._sharedGeos.pencilLead, this._sharedMats.pencilGraphite);
          lead.position.y = 2.95;
          const ferrule = new THREE.Mesh(this._sharedGeos.pencilFerrule, this._sharedMats.aluminum);
          ferrule.position.y = -2.08;
          const eraser = new THREE.Mesh(this._sharedGeos.pencilEraser, this._sharedMats.pencilEraser);
          eraser.position.y = -2.36;
          prop.add(shaft, woodCone, lead, ferrule, eraser);
          prop.position.y = 2.5;
          prop.rotation.z = side * 0.22;
          obsRadius = 0.55;
          obsHeight = 5.1;
          obsTag = 'GIANT PENCIL';
        } else {
          prop = new THREE.Mesh(this._sharedGeos.blade, this._sharedMats.grassBlade);
          prop.position.y = 1.6;
          prop.rotation.z = side * 0.16;
          obsRadius = 0.42;
          obsHeight = 3.4;
          obsTag = 'GIANT STALK';
        }
      } else if (biome.id === 'desert') {
        const isCactus = i % 2 === 0;
        prop = new THREE.Mesh(isCactus ? this._sharedGeos.blade : this._sharedGeos.block, isCactus ? this._sharedMats.cactus : this._sharedMats.woodDark);
        prop.position.y = 1.6;
        prop.scale.set(1.2, 1.35, 1.2);
        obsRadius = isCactus ? 0.52 : 1.62;
        obsHeight = isCactus ? 4.6 : 3.5;
        obsTag = isCactus ? 'GIANT CACTUS' : 'DESERT BLOCK';
      } else {
        prop = new THREE.Mesh(this._sharedGeos.crystal, this._sharedMats.iceCrystal);
        prop.position.y = 2.1;
        prop.rotation.z = side * 0.14;
        obsRadius = 1.15;
        obsHeight = 4.6;
        obsTag = 'ICE CRYSTAL';
      }

      prop.position.x = x;
      prop.position.z = z;
      prop.position.y += y;
      prop.traverse((c) => { if (c.isMesh) { c.castShadow = true; c.receiveShadow = true; } });
      group.add(prop);

      this.obstacles.push({
        chunkIdx,
        kind: 'cylinder',
        x,
        z,
        radius: obsRadius,
        halfW: obsRadius,
        halfD: obsRadius,
        minY: y - 0.3,
        maxY: y + obsHeight,
        tag: obsTag,
      });
    }
  }

  _populatePickupsAndArches(group, startZ, endZ, chunkIdx, biome) {
    // Curved coin arc across lateral road lanes
    const arcBaseZ = startZ + 22 + (chunkIdx % 2) * 14;
    for (let i = 0; i < 5; i++) {
      const z = arcBaseZ + i * 3.4;
      if (z < 18) continue;
      const lat = Math.sin(chunkIdx * 1.9 + i * 0.45) * (ROAD_HALF_WIDTH * 0.55);
      const x = this.sampleRoadCenterX(z) + lat;
      const y = this.sampleHeight(x, z) + 0.85 + (i === 2 ? 0.5 : 0);
      const coin = new THREE.Mesh(this._sharedGeos.coin, this._sharedMats.coin);
      coin.rotation.z = Math.PI * 0.5;
      coin.position.set(x, y, z);
      coin.castShadow = true;
      group.add(coin);
      this.pickups.push({ type: 'coin', mesh: coin, baseY: y, x, z, chunkIdx, collected: false });
    }

    // Fuel jerrycan at configured FUEL_CAN_INTERVAL_METERS intervals
    while (this.nextFuelZ >= startZ && this.nextFuelZ < endZ) {
      const fz = this.nextFuelZ;
      const fx = this.sampleRoadCenterX(fz);
      const fy = this.sampleHeight(fx, fz) + 0.95;
      const can = new THREE.Mesh(this._sharedGeos.fuel, this._sharedMats.fuel);
      can.position.set(fx, fy, fz);
      can.castShadow = true;
      group.add(can);
      this.pickups.push({ type: 'fuel', mesh: can, baseY: fy, x: fx, z: fz, chunkIdx, collected: false });
      this.nextFuelZ += FUEL_CAN_INTERVAL_METERS;
    }

    // Low overhead Red Structural Steel Truss Bridge past 120m (clearable safely underneath, snaps neck if jumped into!)
    if (startZ >= 120 && chunkIdx % 2 === 1) {
      const oz = startZ + 48;
      const cx = this.sampleRoadCenterX(oz);
      const gy = this.sampleHeight(cx, oz);
      const clearanceY = gy + 2.35;
      const arch = new THREE.Group();

      const lowerChord = new THREE.Mesh(this._sharedGeos.trussChord, this._sharedMats.steelRed);
      lowerChord.position.set(cx, clearanceY + 0.14, oz);
      const upperChord = new THREE.Mesh(this._sharedGeos.trussChord, this._sharedMats.steelRed);
      upperChord.position.set(cx, clearanceY + 1.05, oz);
      const hazardStrip = new THREE.Mesh(this._sharedGeos.hazardBar, this._sharedMats.hazard);
      hazardStrip.position.set(cx, clearanceY + 0.04, oz);

      // Vertical bolted steel piers & concrete footings
      const postLX = cx - ROAD_HALF_WIDTH - 0.3;
      const postRX = cx + ROAD_HALF_WIDTH + 0.3;
      const pL = new THREE.Mesh(this._sharedGeos.trussPost, this._sharedMats.steelRed);
      pL.position.set(postLX, gy + 1.4, oz);
      const pR = new THREE.Mesh(this._sharedGeos.trussPost, this._sharedMats.steelRed);
      pR.position.set(postRX, gy + 1.4, oz);
      const footL = new THREE.Mesh(this._sharedGeos.trussFooting, this._sharedMats.concrete);
      footL.position.set(postLX, gy + 0.18, oz);
      const footR = new THREE.Mesh(this._sharedGeos.trussFooting, this._sharedMats.concrete);
      footR.position.set(postRX, gy + 0.18, oz);

      // Criss-cross Warren steel truss diagonal web struts front & back
      for (let k = -4; k <= 4; k++) {
        for (const fzOff of [-0.52, 0.52]) {
          const strut = new THREE.Mesh(this._sharedGeos.trussStrut, this._sharedMats.steelRed);
          strut.position.set(cx + k * 1.32, clearanceY + 0.60, oz + fzOff);
          strut.rotation.z = k % 2 === 0 ? 0.68 : -0.68;
          arch.add(strut);
        }
      }

      arch.add(lowerChord, upperChord, hazardStrip, pL, pR, footL, footR);
      arch.traverse((c) => { if (c.isMesh) { c.castShadow = true; c.receiveShadow = true; } });
      group.add(arch);

      this.overheads.push({
        chunkIdx,
        minX: cx - ROAD_HALF_WIDTH - 0.6,
        maxX: cx + ROAD_HALF_WIDTH + 0.6,
        minY: clearanceY,
        maxY: clearanceY + 0.95,
        minZ: oz - 0.7,
        maxZ: oz + 0.7,
      });

      this.obstacles.push(
        {
          chunkIdx,
          kind: 'box',
          x: postLX,
          z: oz,
          radius: 0.45,
          halfW: 0.38,
          halfD: 0.38,
          minY: gy - 0.9,
          maxY: gy + 3.7,
          tag: 'BRIDGE PILLAR',
        },
        {
          chunkIdx,
          kind: 'box',
          x: postRX,
          z: oz,
          radius: 0.45,
          halfW: 0.38,
          halfD: 0.38,
          minY: gy - 0.9,
          maxY: gy + 3.7,
          tag: 'BRIDGE PILLAR',
        }
      );
    }
  }

  _disposeChunk(chunk) {
    if (chunk.foliageBundle) {
      this._releaseFoliageBundle(chunk.foliageBundle);
    }
    this.scene.remove(chunk.group);
    chunk.mesh.geometry.dispose();
  }

  dispose() {
    this.clear();
    if (this.mountainsGroup) {
      this.scene.remove(this.mountainsGroup);
    }
    if (this.cloudsGroup) {
      this.scene.remove(this.cloudsGroup);
    }
    for (const bundle of this._foliagePool) {
      bundle.grass.dispose();
      bundle.rocks.dispose();
      bundle.shrubs.dispose();
      bundle.pineCanopies.dispose();
      bundle.pineTrunks.dispose();
      bundle.broadCanopies.dispose();
      bundle.broadTrunks.dispose();
    }
    this._foliagePool = [];
    for (const g of this._geos) g.dispose();
    for (const m of this._mats) m.dispose();
    for (const t of this._texs) t.dispose();
  }
}
