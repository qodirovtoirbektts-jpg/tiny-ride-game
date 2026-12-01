import * as THREE from 'three';
import { VEHICLE_ORDER, getBiomeAtDistance } from './config/catalog.js';
import { saveManager } from './core/saveManager.js';
import { backendService } from './core/backendService.js';
import { webAudio } from './audio/webAudioEngine.js';
import { TerrainSystem } from './world/terrainSystem.js';
import { DustParticleSystem } from './world/dustSystem.js';
import { SkidMarkSystem } from './world/skidSystem.js';
import { ConvertibleCarModel } from './vehicle/convertibleModel.js';
import { VehiclePhysics } from './vehicle/vehiclePhysics.js';
import { CameraController } from './camera/cameraController.js';
import { HudUi } from './ui/hudUi.js';

const STATE = {
  MENU: 'MENU',
  COUNTDOWN: 'COUNTDOWN',
  PLAYING: 'PLAYING',
  PAUSED: 'PAUSED',
  CRASH_SLOWMO: 'CRASH_SLOWMO',
  GAME_OVER: 'GAME_OVER',
};

class TinyRide3DApp {
  constructor() {
    this.canvas = document.getElementById('scene-canvas');
    this.uiRoot = document.getElementById('ui-root');
    this.shell = document.getElementById('game-shell');
    this.vignette = document.getElementById('crash-vignette');

    this._initRendererAndScene();

    this.terrain = new TerrainSystem(this.scene);
    this.dust = new DustParticleSystem(this.scene);
    this.skids = new SkidMarkSystem(this.scene);
    this.physics = new VehiclePhysics();
    this.camCtrl = new CameraController(this.camera);

    this.previewVehicleId = saveManager.data.selected_vehicle || 'buggy';
    this.carModel = null;

    this.state = STATE.MENU;
    this.countdownTimer = 0;
    this.countdownStep = 4;
    this.slowMoTimer = 0;
    this.crashDelayTimer = 0;
    this.runCoins = 0;
    this.revivedOnce = false;
    this.totalTime = 0;
    this.lastBiomeId = 'valley';
    this._skidTimer = 0;
    this._nitroHapticTimer = 0;
    this._skidNormal = new THREE.Vector3(0, 1, 0);

    this.ui = new HudUi(this.uiRoot, this.shell, this.vignette, {
      onCycleVehicle: (dir) => this._cycleMenuVehicle(dir),
      onSelectVehicle: (vid) => this._selectMenuVehicle(vid),
      onStartRace: (vid) => this._startRace(vid),
      onCycleCamera: () => this._cycleCamera(),
      onTogglePause: () => this._togglePause(),
      onQuickRestart: () => this._startRace(saveManager.data.selected_vehicle),
      onReturnMenu: () => this._enterMenu(),
      onNudge: () => this._nudgeCar(),
      onRevive: () => this._reviveAfterCrash(),
      getActiveTrackId: () => this.terrain.currentBiomeId || 'valley_01',
    });

    this._setupResize();
    document.addEventListener('visibilitychange', () => webAudio.refreshMusic());
    this._enterMenu();
    backendService.fetchRemoteConfig();

    this._lastFrame = performance.now();
    requestAnimationFrame((now) => this._frame(now));
  }

  _initRendererAndScene() {
    this.renderer = new THREE.WebGLRenderer({
      canvas: this.canvas,
      antialias: true,
      powerPreference: 'high-performance',
    });
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
    this.renderer.setSize(window.innerWidth, window.innerHeight, false);
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.08;

    this.scene = new THREE.Scene();
    this.skyColor = new THREE.Color('#8fd3f4');
    this.hemiTargetColor = new THREE.Color('#b3e5fc');
    this.scene.background = this.skyColor.clone();
    this.scene.fog = new THREE.FogExp2('#8fd3f4', 0.0085);

    this.camera = new THREE.PerspectiveCamera(62, window.innerWidth / window.innerHeight, 0.14, 240);

    // Rich outdoor lighting + environmental hemisphere bounce + crisp Directional Sun shadows
    this.hemiLight = new THREE.HemisphereLight('#b3e5fc', '#4e6048', 0.85);
    this.scene.add(this.hemiLight);

    this.sunLight = new THREE.DirectionalLight('#fff8e1', 2.25);
    this.sunLight.castShadow = true;
    this.sunLight.shadow.mapSize.set(1024, 1024);
    this.sunLight.shadow.camera.near = 2;
    this.sunLight.shadow.camera.far = 90;
    const d = 24;
    this.sunLight.shadow.camera.left = -d;
    this.sunLight.shadow.camera.right = d;
    this.sunLight.shadow.camera.top = d;
    this.sunLight.shadow.camera.bottom = -d;
    this.sunLight.shadow.bias = -0.0005;
    this.scene.add(this.sunLight);
    this.scene.add(this.sunLight.target);

    // Soft opposite fill light so metallic paint & suspension undersides look crisp
    this.fillLight = new THREE.DirectionalLight('#b3e5fc', 0.55);
    this.fillLight.position.set(-14, 10, -12);
    this.scene.add(this.fillLight);
  }

  _setupResize() {
    window.addEventListener('resize', () => {
      const w = window.innerWidth;
      const h = Math.max(1, window.innerHeight);
      this.camera.aspect = w / h;
      this.camera.updateProjectionMatrix();
      this.renderer.setSize(w, h, false);
    });
  }

  _spawnCarModel(vehicleId) {
    if (this.carModel) {
      this.scene.remove(this.carModel.root);
      this.carModel.dispose();
    }
    const upgrades = saveManager.data.upgrades[vehicleId] || {};
    this.carModel = new ConvertibleCarModel(vehicleId, upgrades);
    this.scene.add(this.carModel.root);
  }

  _vibrate(pattern) {
    if (!saveManager.data.settings.vibration) return;
    if (typeof navigator !== 'undefined' && typeof navigator.vibrate === 'function') {
      try { navigator.vibrate(pattern); } catch (_) { /* ignore */ }
    }
  }

  _enterMenu() {
    this.state = STATE.MENU;
    webAudio.setEngineActive(false);
    webAudio.setMusicActive(true, 0.035);
    this.skids.reset();
    this.ui.setCrashEffects(false);
    this.terrain.reset(42);
    this._selectMenuVehicle(saveManager.data.selected_vehicle || 'buggy');
  }

  _cycleMenuVehicle(dir) {
    const idx = VEHICLE_ORDER.indexOf(this.previewVehicleId);
    const nextIdx = (idx + dir + VEHICLE_ORDER.length) % VEHICLE_ORDER.length;
    this._selectMenuVehicle(VEHICLE_ORDER[nextIdx]);
  }

  _selectMenuVehicle(vid) {
    this.previewVehicleId = vid;
    if (saveManager.data.unlocked_vehicles.includes(vid)) {
      saveManager.data.selected_vehicle = vid;
      saveManager.save();
    }
    this._spawnCarModel(vid);
    const upgrades = saveManager.data.upgrades[vid] || {};
    this.physics.reset(vid, upgrades, this.terrain);
    this.carModel.syncFromPhysics(this.physics, 0.016);
    this._applyBiomeAtmosphere(getBiomeAtDistance(0), 1);
    this.ui.renderMenu(vid);
  }

  _startRace(vid) {
    const chosenId = saveManager.data.unlocked_vehicles.includes(vid) ? vid : saveManager.data.selected_vehicle;
    this.state = STATE.COUNTDOWN;
    this.countdownTimer = 2.6;
    this.countdownStep = 4;
    this.slowMoTimer = 0;
    this.crashDelayTimer = 0;
    this.runCoins = 0;
    this.revivedOnce = false;
    this.lastBiomeId = 'valley';
    this._skidTimer = 0;
    this._nitroHapticTimer = 0;

    this.ui.setCrashEffects(false);
    this.skids.reset();
    this.terrain.reset(Math.random() * 5000);
    this.terrain.currentBiomeId = 'valley_01';
    this._spawnCarModel(chosenId);
    const upgrades = saveManager.data.upgrades[chosenId] || {};
    this.physics.reset(chosenId, upgrades, this.terrain);
    this.carModel.syncFromPhysics(this.physics, 0.016);
    this.camCtrl.snapImmediate(this.physics, this.carModel);

    this.ui.renderGameHud(this.camCtrl.mode);
    webAudio.setEngineActive(true);
    webAudio.setMusicActive(true, 0.06);
    this._applyBiomeAtmosphere(getBiomeAtDistance(0), 1);
  }

  _cycleCamera() {
    if (this.state === STATE.MENU) return;
    const modeName = this.camCtrl.cycleMode();
    this.ui.setCameraLabel(modeName);
    this.ui.showToast(`CAMERA: ${modeName}`, '#4fc3f7', 0.9);
  }

  _togglePause() {
    if (this.state === STATE.PLAYING) {
      this.state = STATE.PAUSED;
      webAudio.setEngineActive(false);
      webAudio.setMusicActive(false);
      this.ui.showPauseModal();
    } else if (this.state === STATE.PAUSED) {
      this.state = STATE.PLAYING;
      webAudio.setEngineActive(true);
      webAudio.setMusicActive(true, 0.06);
    }
  }

  _nudgeCar() {
    if (this.state !== STATE.PLAYING || this.physics.isDriverDead) return;
    this.physics.nudge(this.terrain);
    webAudio.playLanding(6);
    this._vibrate([35]);
    this.ui.showToast('NUDGED UPRIGHT!', '#66bb6a', 0.9);
  }

  _reviveAfterCrash() {
    if (this.state !== STATE.GAME_OVER) return;
    this.revivedOnce = true;
    this.ui._removeModal();
    this.ui.setCrashEffects(false);
    this.carModel.driver.reset();
    this.physics.revive(this.terrain);
    this.carModel.syncFromPhysics(this.physics, 0.016);
    this.camCtrl.snapImmediate(this.physics, this.carModel);
    this.state = STATE.PLAYING;
    webAudio.setEngineActive(true);
    webAudio.setMusicActive(true, 0.06);
    this.ui.showToast('BACK ON TRACK!', '#66bb6a', 1.2);
  }

  _handleNeckSnap(reason, latDir, fwdDir, strength) {
    if (this.state !== STATE.PLAYING) return;
    this.state = STATE.CRASH_SLOWMO;
    this.slowMoTimer = 0.25;     // 0.25s slow-mo hit-stop!
    this.crashDelayTimer = 1.5;  // 1.5s delay so player sees ragdoll neck slump!

    this.carModel.driver.snapNeck(latDir, fwdDir, strength);
    webAudio.setEngineActive(false);
    webAudio.setMusicActive(false);
    webAudio.playNeckSnap();
    this._vibrate([95, 35, 150]);
    this.camCtrl.addShake(0.65, 0.36);
    this.ui.setCrashEffects(true);
    this.ui.showToast('💀 CRACK! NECK BROKEN!', '#ff5252', 1.45);
    this._pendingDeathReason = reason;
  }

  _finishRun(reason) {
    this.state = STATE.GAME_OVER;
    webAudio.setEngineActive(false);
    webAudio.setMusicActive(false);

    const dist = this.physics.distanceMeters;
    const score = this.physics.score;
    const flips = this.physics.flips;
    const prevBest = saveManager.data.best_distance || 0;
    const trackId = this.terrain.currentBiomeId || 'valley_01';
    saveManager.recordRun(dist, score, flips, trackId);

    backendService.submitRunScore(dist, score, this.physics.spec.id, trackId);
    backendService.syncProfile();

    this.ui.showGameOverModal({
      reason,
      distance: dist,
      score,
      flips,
      runCoins: this.runCoins,
      isNewRecord: dist > prevBest,
      revivedOnce: this.revivedOnce,
    });
  }

  _applyBiomeAtmosphere(biome, blendFactor) {
    this.terrain.currentBiomeId = `${biome.id}_01`;
    this.skyColor.set(biome.fogColor);
    this.hemiTargetColor.set(biome.skyBottom);
    const k = Math.min(1, blendFactor);
    this.scene.background.lerp(this.skyColor, k);
    this.scene.fog.color.lerp(this.skyColor, k);
    this.hemiLight.color.lerp(this.hemiTargetColor, k * 0.5);
  }

  _emitSkidMarksAndSparks(dt, stepInput) {
    const p = this.physics;
    const s = p.spec;
    const hardBrake = Boolean(stepInput.brake && p.forwardSpeed > 8);
    const sliding = Math.abs(p.latSpeed) > 3.2;
    const rearGrounded = p.wheelGround[2] || p.wheelGround[3];
    const frontGrounded = p.wheelGround[0] || p.wheelGround[1];

    if ((sliding || hardBrake) && (rearGrounded || (hardBrake && frontGrounded))) {
      this._skidTimer -= dt;
      if (this._skidTimer <= 0) {
        this._skidTimer = 0.032;
        const halfTW = s.trackWidth * 0.5;
        const halfWB = s.wheelbase * 0.5;
        const lenScale = THREE.MathUtils.clamp(Math.abs(p.forwardSpeed) * 0.055, 0.85, 1.75);
        const startIdx = hardBrake ? 0 : 2;

        for (let i = startIdx; i < 4; i++) {
          if (!p.wheelGround[i]) continue;
          const xSign = (i === 0 || i === 2) ? 1 : -1;
          const zSign = i < 2 ? 1 : -1;
          const wx = p.pos.x + p._right.x * xSign * halfTW + p._fwd.x * zSign * halfWB;
          const wz = p.pos.z + p._right.z * xSign * halfTW + p._fwd.z * zSign * halfWB;
          const wy = this.terrain.sampleHeight(wx, wz);
          this.terrain.sampleSurfaceNormal(wx, wz, this._skidNormal);
          this.skids.stamp(
            wx, wy, wz, p.yaw,
            this._skidNormal.x, this._skidNormal.y, this._skidNormal.z,
            hardBrake ? 1.15 : 1.0, lenScale
          );

          const isSpark = (hardBrake && p.forwardSpeed > 15 && Math.random() < 0.35);
          this.dust.emit(
            wx + (Math.random() - 0.5) * 0.16,
            wy + 0.08,
            wz + (Math.random() - 0.5) * 0.16,
            -p._fwd.x * 2.2 + (Math.random() - 0.5) * 1.6,
            isSpark ? (2.0 + Math.random() * 2.2) : (0.9 + Math.random() * 1.4),
            -p._fwd.z * 2.2 + (Math.random() - 0.5) * 1.6,
            isSpark ? 0xffb74d : 0xd7ccc8,
            isSpark ? 0.20 : 0.34,
            isSpark ? 0.25 : 0.38
          );
        }
      }
    } else {
      this._skidTimer = 0;
    }
    this.skids.flush();
  }

  _updateSunLight() {
    const px = this.physics.pos.x;
    const py = this.physics.pos.y;
    const pz = this.physics.pos.z;
    this.sunLight.position.set(px + 18, py + 28, pz + 16);
    this.sunLight.target.position.set(px, py, pz + 4);
    this.sunLight.target.updateMatrixWorld();
  }

  _frame(now) {
    const rawDt = Math.min(0.05, Math.max(0.001, (now - this._lastFrame) / 1000));
    this._lastFrame = now;
    this.totalTime += rawDt;

    if (this.state === STATE.MENU) {
      this.carModel.driver.updateDynamics(rawDt, 0, 0, 0, Math.sin(this.totalTime) * 0.15, this.carModel.chassisGroup.quaternion);
      this.camCtrl.updateMenuOrbit(this.totalTime, this.physics.pos);
      this.terrain.animatePickups(this.totalTime);
      this._updateSunLight();
      this.renderer.render(this.scene, this.camera);
    } else if (this.state === STATE.COUNTDOWN) {
      this.countdownTimer -= rawDt;
      const step = Math.ceil(this.countdownTimer / 0.8);
      if (step !== this.countdownStep && step >= 0) {
        this.countdownStep = step;
        if (step >= 1 && step <= 3) {
          this.ui.setCountdownText(String(step));
          webAudio.playCountdown(false);
        } else if (step === 0) {
          this.ui.setCountdownText('GO!');
          webAudio.playCountdown(true);
        }
      }
      if (this.countdownTimer <= 0) {
        this.ui.setCountdownText('');
        this.state = STATE.PLAYING;
      }
      this.physics.step(rawDt, { gas: false, brake: false, steerLeft: false, steerRight: false }, this.terrain, this.dust);
      this.carModel.syncFromPhysics(this.physics, rawDt);
      this.camCtrl.update(rawDt, this.physics, this.carModel, this.terrain);
      this.terrain.animatePickups(this.totalTime);
      this._updateSunLight();
      this.renderer.render(this.scene, this.camera);
    } else if (this.state === STATE.PLAYING || this.state === STATE.CRASH_SLOWMO) {
      let simDt = rawDt;
      if (this.state === STATE.CRASH_SLOWMO) {
        if (this.slowMoTimer > 0) {
          this.slowMoTimer -= rawDt;
          simDt = rawDt * 0.28; // Slow-mo hit-stop
        }
        this.crashDelayTimer -= rawDt;
        if (this.crashDelayTimer <= 0) {
          this._finishRun(this._pendingDeathReason || 'FATAL HEAD INJURY');
        }
      }

      const emptyInput = { gas: false, brake: false, steerLeft: false, steerRight: false };
      const stepInput = this.state === STATE.PLAYING ? this.ui.input : emptyInput;

      this.physics.step(simDt, stepInput, this.terrain, this.dust, {
        onCoin: (amt) => {
          this.runCoins += amt;
          saveManager.addCoins(amt);
          webAudio.playCoin();
        },
        onFuel: () => {
          webAudio.playFuel();
          webAudio.playNitro();
          this._vibrate([12]);
          this._nitroHapticTimer = 0.28;
          this.ui.showToast('⛽ FULL FUEL + NITRO!', '#00e5ff', 1.2);
        },
        onLowFuel: () => {
          webAudio.playLowFuel();
          this.ui.showToast('⚠ LOW FUEL!', '#ff7043', 1.1);
        },
        onLanding: (impact) => {
          if (impact > 4.2) {
            webAudio.playLanding(impact);
            this._vibrate([35]);
            this.camCtrl.addShake(Math.min(0.45, impact * 0.035), 0.22);
          }
        },
        onStunt: (label, combo) => {
          webAudio.playStunt(combo);
          this.ui.showToast(label, '#ffd54f', 1.25);
        },
        onNeckSnap: (reason, latDir, fwdDir, strength) => {
          this._handleNeckSnap(reason, latDir, fwdDir, strength);
        },
        onOutOfFuel: () => {
          this._finishRun('Tank ran dry — find Fuel cans every 180m!');
        },
      });

      this.terrain.updateAroundZ(this.physics.pos.z);
      this.terrain.animatePickups(this.totalTime);
      this._emitSkidMarksAndSparks(simDt, stepInput);
      this.dust.update(simDt);
      this.carModel.syncFromPhysics(this.physics, simDt);
      this.camCtrl.update(rawDt, this.physics, this.carModel, this.terrain);

      if (this.state === STATE.PLAYING && this.physics.nitroTimer > 0) {
        this._nitroHapticTimer -= rawDt;
        if (this._nitroHapticTimer <= 0) {
          this._nitroHapticTimer = 0.28;
          this._vibrate([12]);
        }
      } else {
        this._nitroHapticTimer = 0;
      }

      const biome = getBiomeAtDistance(this.physics.distanceMeters);
      if (biome.id !== this.lastBiomeId) {
        this.lastBiomeId = biome.id;
        this.ui.showToast(`🌍 ${biome.name.toUpperCase()}`, '#4fc3f7', 1.5);
      }
      this._applyBiomeAtmosphere(biome, rawDt * 1.8);
      this.ui.updateHud(rawDt, this.physics, biome, this.runCoins);

      if (this.state === STATE.PLAYING) {
        webAudio.updateEngine(
          Math.min(1, Math.abs(this.physics.forwardSpeed) / Math.max(10, this.physics.spec.topSpeed)),
          stepInput.gas && this.physics.fuelSeconds > 0,
          Math.min(1, Math.abs(this.physics.forwardSpeed) / 40)
        );
      }

      this._updateSunLight();
      this.renderer.render(this.scene, this.camera);
    } else if (this.state === STATE.PAUSED || this.state === STATE.GAME_OVER) {
      // Keep rendering softly (e.g. ragdoll settled inside cockpit/3rd-person) while modal is up
      if (this.state === STATE.GAME_OVER && this.carModel) {
        this.carModel.syncFromPhysics(this.physics, rawDt * 0.4);
      }
      this.renderer.render(this.scene, this.camera);
    }

    requestAnimationFrame((t) => this._frame(t));
  }
}

window.addEventListener('DOMContentLoaded', () => {
  new TinyRide3DApp();
});
