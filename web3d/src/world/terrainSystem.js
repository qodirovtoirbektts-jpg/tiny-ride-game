import * as THREE from 'three';
import { CHUNK_LENGTH_METERS, FUEL_CAN_INTERVAL_METERS, getBiomeAtDistance } from '../config/catalog.js';

const ROAD_HALF_WIDTH = 5.4;
const SHOULDER_HALF_WIDTH = 22.0;

export class TerrainSystem {
  constructor(scene) {
    this.scene = scene;
    this.chunks = new Map();
    this.pickups = [];
    this.overheads = [];
    this.obstacles = [];
    this.currentChunkIdx = 0;
    this.seed = Math.random() * 1000;
    this.nextFuelZ = FUEL_CAN_INTERVAL_METERS;
    this._sharedMats = this._createMaterials();
    this._sharedGeos = this._createSharedGeos();
  }

  _createMaterials() {
    return {
      coin: new THREE.MeshStandardMaterial({ color: '#ffca28', metalness: 0.78, roughness: 0.22, emissive: '#ff8f00', emissiveIntensity: 0.2 }),
      fuel: new THREE.MeshStandardMaterial({ color: '#e53935', metalness: 0.25, roughness: 0.38, emissive: '#b71c1c', emissiveIntensity: 0.18 }),
      capGold: new THREE.MeshStandardMaterial({ color: '#ffd54f', roughness: 0.3 }),
      wood: new THREE.MeshStandardMaterial({ color: '#8d6e63', roughness: 0.82 }),
      woodDark: new THREE.MeshStandardMaterial({ color: '#5d4037', roughness: 0.85 }),
      sodaRed: new THREE.MeshStandardMaterial({ color: '#d32f2f', metalness: 0.55, roughness: 0.28 }),
      sodaBlue: new THREE.MeshStandardMaterial({ color: '#1976d2', metalness: 0.55, roughness: 0.28 }),
      silver: new THREE.MeshStandardMaterial({ color: '#cfd8dc', metalness: 0.82, roughness: 0.22 }),
      cactus: new THREE.MeshStandardMaterial({ color: '#2e7d32', roughness: 0.75 }),
      iceCrystal: new THREE.MeshStandardMaterial({ color: '#80deea', metalness: 0.2, roughness: 0.15, transparent: true, opacity: 0.86 }),
      grassBlade: new THREE.MeshStandardMaterial({ color: '#43a047', roughness: 0.7 }),
    };
  }

  _createSharedGeos() {
    return {
      coin: new THREE.CylinderGeometry(0.45, 0.45, 0.12, 16),
      fuel: new THREE.BoxGeometry(0.68, 0.84, 0.46),
      can: new THREE.CylinderGeometry(1.15, 1.15, 3.8, 16),
      canLid: new THREE.CylinderGeometry(1.08, 1.15, 0.22, 16),
      block: new THREE.BoxGeometry(2.6, 2.6, 2.6),
      pencil: new THREE.CylinderGeometry(0.45, 0.45, 5.2, 8),
      blade: new THREE.ConeGeometry(0.42, 3.6, 5),
      beam: new THREE.BoxGeometry(ROAD_HALF_WIDTH * 2.2, 0.85, 1.25),
      post: new THREE.BoxGeometry(0.7, 4.6, 0.7),
      crystal: new THREE.ConeGeometry(1.2, 4.8, 6),
    };
  }

  reset(seedVal = Math.random() * 1000) {
    this.clear();
    this.seed = seedVal;
    this.currentChunkIdx = 0;
    this.nextFuelZ = FUEL_CAN_INTERVAL_METERS;
    for (let i = -1; i <= 1; i++) this._spawnChunk(i);
  }

  clear() {
    for (const chunk of this.chunks.values()) this._disposeChunk(chunk);
    this.chunks.clear();
    this.pickups = [];
    this.overheads = [];
    this.obstacles = [];
  }

  sampleRoadCenterX(z) {
    if (z <= 18) return 0;
    const blend = Math.min(1, (z - 18) / 28);
    return (Math.sin((z + this.seed) * 0.014) * 7.5 + Math.cos((z + this.seed * 0.5) * 0.0055) * 5.2) * blend;
  }

  sampleHeight(x, z) {
    if (z <= 12) return 0;
    const blend = Math.min(1, (z - 12) / 24);
    const dist = Math.max(0, z);
    let amp = 2.2;
    let freq = 0.055;
    if (dist < 500) {
      const t = dist / 500;
      amp = 1.8 + t * 2.4;
      freq = 0.048 + t * 0.015;
    } else if (dist < 1500) {
      const t = (dist - 500) / 1000;
      amp = 4.2 + t * 3.8;
      freq = 0.063 + t * 0.018;
    } else {
      const t = Math.min(1, (dist - 1500) / 1500);
      amp = 8.0 + t * 3.5;
      freq = 0.081 + t * 0.014;
    }

    const macro = Math.sin((z + this.seed) * freq) * amp * 0.65 + Math.cos((z + this.seed * 1.7) * freq * 1.85) * amp * 0.35;
    // Periodic launch ramps
    let ramp = 0;
    if (dist > 140) {
      const phase = z % 115;
      if (phase > 68 && phase < 92) ramp = Math.sin(((phase - 68) / 24) * Math.PI * 0.5) * amp * 0.45;
    }

    const cx = this.sampleRoadCenterX(z);
    const lat = x - cx;
    // Lateral ripples/moguls for real left/right independent suspension articulation
    const ripple = Math.sin(z * 0.24) * (lat / ROAD_HALF_WIDTH) * 0.32 * blend;
    // Banked road edges gently cradle vehicle while allowing high-edge drops
    const absLat = Math.abs(lat);
    const bank = absLat > ROAD_HALF_WIDTH ? (absLat - ROAD_HALF_WIDTH) * 0.42 : 0;
    return (macro + ramp) * blend + ripple + bank;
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
    this.pickups = this.pickups.filter((p) => !p.collected && p.chunkIdx >= this.currentChunkIdx - 1);
    this.overheads = this.overheads.filter((o) => o.chunkIdx >= this.currentChunkIdx - 1);
    this.obstacles = this.obstacles.filter((o) => o.chunkIdx >= this.currentChunkIdx - 1);
  }

  animatePickups(timeSec) {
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

    if (chunkIdx >= 0) {
      this._populateGiantProps(group, startZ, chunkIdx, biome);
      this._populatePickupsAndArches(group, startZ, endZ, chunkIdx, biome);
    }

    this.scene.add(group);
    this.chunks.set(chunkIdx, { chunkIdx, group, mesh });
  }

  _buildChunkGeometry(startZ, endZ, biome) {
    const stepsZ = 40;
    const colsX = 11;
    const positions = [];
    const colors = [];
    const indices = [];
    const roadC = new THREE.Color(biome.roadColor);
    const curbC = new THREE.Color(biome.curbColor);
    const sideC = new THREE.Color(biome.shoulderColor);

    for (let iz = 0; iz <= stepsZ; iz++) {
      const z = startZ + (iz / stepsZ) * (endZ - startZ);
      const cx = this.sampleRoadCenterX(z);
      for (let ix = 0; ix <= colsX; ix++) {
        const u = (ix / colsX) * 2 - 1;
        const lat = u * SHOULDER_HALF_WIDTH;
        const x = cx + lat;
        const y = this.sampleHeight(x, z);
        positions.push(x, y, z);

        const aLat = Math.abs(lat);
        let c = sideC;
        if (aLat <= ROAD_HALF_WIDTH - 0.55) {
          c = Math.abs(lat) < 0.22 && iz % 4 < 2 ? curbC : roadC;
        } else if (aLat <= ROAD_HALF_WIDTH + 0.35) {
          c = iz % 2 === 0 ? curbC : sideC;
        }
        colors.push(c.r, c.g, c.b);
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
    geo.setAttribute('color', new THREE.Float32BufferAttribute(colors, 3));
    geo.setIndex(indices);
    geo.computeVertexNormals();
    const mat = new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.85, metalness: 0.05 });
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
      if (biome.id === 'valley') {
        if (i % 4 === 0) {
          prop = new THREE.Group();
          const body = new THREE.Mesh(this._sharedGeos.can, i % 8 === 0 ? this._sharedMats.sodaRed : this._sharedMats.sodaBlue);
          body.position.y = 1.9;
          const lid = new THREE.Mesh(this._sharedGeos.canLid, this._sharedMats.silver);
          lid.position.y = 3.85;
          prop.add(body, lid);
          obsRadius = 1.15;
          obsHeight = 3.9;
          obsTag = 'GIANT SODA CAN';
        } else if (i % 4 === 1) {
          prop = new THREE.Mesh(this._sharedGeos.block, i % 3 === 0 ? this._sharedMats.wood : this._sharedMats.capGold);
          prop.position.y = 1.2;
          prop.rotation.y = (i * 0.7) % Math.PI;
          obsRadius = 1.45;
          obsHeight = 2.6;
          obsTag = 'WOODEN BLOCK';
        } else if (i % 4 === 2) {
          prop = new THREE.Mesh(this._sharedGeos.pencil, this._sharedMats.sodaRed);
          prop.position.y = 2.4;
          prop.rotation.z = side * 0.22;
          obsRadius = 0.55;
          obsHeight = 4.9;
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

    // Fuel jerrycan strictly every 180 meters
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

    // Low overhead wooden toy arch / bridge beam past 120m (clearable safely at low height, snaps neck if jumped into!)
    if (startZ >= 120 && chunkIdx % 2 === 1) {
      const oz = startZ + 48;
      const cx = this.sampleRoadCenterX(oz);
      const gy = this.sampleHeight(cx, oz);
      const clearanceY = gy + 2.35;
      const beamMat = biome.id === 'arctic' ? this._sharedMats.iceCrystal : this._sharedMats.wood;
      const postMat = biome.id === 'arctic' ? this._sharedMats.silver : this._sharedMats.woodDark;
      const arch = new THREE.Group();
      const top = new THREE.Mesh(this._sharedGeos.beam, beamMat);
      top.position.set(cx, clearanceY + 0.42, oz);
      const pL = new THREE.Mesh(this._sharedGeos.post, postMat);
      pL.position.set(cx - ROAD_HALF_WIDTH - 0.3, gy + 1.4, oz);
      const pR = new THREE.Mesh(this._sharedGeos.post, postMat);
      pR.position.set(cx + ROAD_HALF_WIDTH + 0.3, gy + 1.4, oz);
      arch.add(top, pL, pR);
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
      // Solid AABB colliders for both vertical arch support pillars
      const postLX = cx - ROAD_HALF_WIDTH - 0.3;
      const postRX = cx + ROAD_HALF_WIDTH + 0.3;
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
    this.scene.remove(chunk.group);
    chunk.mesh.geometry.dispose();
    chunk.mesh.material.dispose();
  }
}
