import * as THREE from 'three';
import {
  FUEL_CAN_INTERVAL_METERS,
  STUCK_WAIT_SECONDS,
  getBiomeAtDistance,
  getEffectiveStats,
} from '../config/catalog.js';

const FIXED_DT = 1 / 120;
const GRAVITY = 20.5;

function clamp(v, min, max) {
  return v < min ? min : v > max ? max : v;
}

function wrapAngle(a) {
  while (a > Math.PI) a -= Math.PI * 2;
  while (a < -Math.PI) a += Math.PI * 2;
  return a;
}

/**
 * 120 Hz fixed-timestep 3D arcade-realistic suspension & chassis solver.
 * Handles 4-wheel spring-damper travel, dynamic squat/dive/roll weight transfer,
 * mid-air flip stunts, overhead arch & inverted head collision neck-snaps.
 */
export class VehiclePhysics {
  constructor() {
    this.spec = getEffectiveStats('buggy', {});
    this.pos = new THREE.Vector3(0, 0.85, 0);
    this.vel = new THREE.Vector3(0, 0, 0);
    this.yaw = 0;
    this.pitch = 0;
    this.roll = 0;
    this.pitchVel = 0;
    this.rollVel = 0;
    this.yawRate = 0;
    this.steerAngle = 0;

    this.wheelComp = [0, 0, 0, 0];     // FL, FR, RL, RR upward travel inside arches
    this.prevWheelComp = [0, 0, 0, 0];
    this.wheelGround = [false, false, false, false];

    this.forwardSpeed = 0;
    this.latSpeed = 0;
    this.accelFwd = 0;
    this.accelLat = 0;
    this.accelVert = 0;
    this.isBraking = false;

    this.isDriverDead = false;
    this.deathReason = '';
    this.fuelSeconds = 30;
    this.maxFuelSeconds = 30;
    this.nitroTimer = 0;
    this.stuckTimer = 0;
    this.canNudge = false;

    this.distanceMeters = 0;
    this.score = 0;
    this.flips = 0;
    this.combo = 0;
    this.airtime = 0;
    this.wasAirborne = false;
    this.airPitchAccum = 0;
    this.lowFuelWarned = false;

    this._accumulator = 0;
    this._dustTimer = 0;
    this._prevSpeedFwd = 0;
    this._prevSpeedLat = 0;
    this._prevVelY = 0;

    // Preallocated scratch objects (zero per-frame GC churn)
    this._euler = new THREE.Euler(0, 0, 0, 'YXZ');
    this._quat = new THREE.Quaternion();
    this._fwd = new THREE.Vector3();
    this._right = new THREE.Vector3();
    this._up = new THREE.Vector3();
    this._mountPos = new THREE.Vector3();
    this._normal = new THREE.Vector3();
    this._headPos = new THREE.Vector3();
  }

  reset(vehicleId, upgrades, terrain) {
    this.spec = getEffectiveStats(vehicleId, upgrades);
    const startZ = 2.0;
    const startX = terrain ? terrain.sampleRoadCenterX(startZ) : 0;
    const startY = (terrain ? terrain.sampleHeight(startX, startZ) : 0) + this.spec.wheelRadius + this.spec.restLength;

    this.pos.set(startX, startY, startZ);
    this.vel.set(0, 0, 0);
    this.yaw = 0;
    this.pitch = 0;
    this.roll = 0;
    this.pitchVel = 0;
    this.rollVel = 0;
    this.yawRate = 0;
    this.steerAngle = 0;

    this.wheelComp.fill(0.08);
    this.prevWheelComp.fill(0.08);
    this.wheelGround.fill(true);

    this.forwardSpeed = 0;
    this.latSpeed = 0;
    this.accelFwd = 0;
    this.accelLat = 0;
    this.accelVert = 0;
    this.isBraking = false;

    this.isDriverDead = false;
    this.deathReason = '';
    this.maxFuelSeconds = this.spec.fuelSeconds;
    this.fuelSeconds = this.spec.fuelSeconds;
    this.nitroTimer = 0;
    this.stuckTimer = 0;
    this.canNudge = false;

    this.distanceMeters = 0;
    this.score = 0;
    this.flips = 0;
    this.combo = 0;
    this.airtime = 0;
    this.wasAirborne = false;
    this.airPitchAccum = 0;
    this.lowFuelWarned = false;

    this._accumulator = 0;
    this._dustTimer = 0;
    this._prevSpeedFwd = 0;
    this._prevSpeedLat = 0;
    this._prevVelY = 0;
  }

  revive(terrain) {
    const safeZ = Math.max(2.0, this.pos.z);
    const safeX = terrain ? terrain.sampleRoadCenterX(safeZ) : this.pos.x;
    const groundY = terrain ? terrain.sampleHeight(safeX, safeZ) : 0;

    this.isDriverDead = false;
    this.deathReason = '';
    this.fuelSeconds = Math.max(this.fuelSeconds, this.maxFuelSeconds * 0.65);
    this.pos.set(safeX, groundY + this.spec.wheelRadius + this.spec.restLength + 0.5, safeZ);
    this.vel.set(0, 0, 0);
    this.yaw = 0;
    this.pitch = 0;
    this.roll = 0;
    this.pitchVel = 0;
    this.rollVel = 0;
    this.yawRate = 0;
    this.stuckTimer = 0;
    this.canNudge = false;
  }

  nudge(terrain) {
    if (this.isDriverDead) return;
    const centerX = terrain ? terrain.sampleRoadCenterX(this.pos.z) : this.pos.x;
    const groundY = terrain ? terrain.sampleHeight(this.pos.x, this.pos.z) : this.pos.y;
    this.pos.y = Math.max(this.pos.y + 0.75, groundY + this.spec.wheelRadius + this.spec.restLength + 0.35);
    this.pos.x = THREE.MathUtils.lerp(this.pos.x, centerX, 0.35);
    this.vel.y = Math.max(this.vel.y, 4.2);
    this.pitch = 0;
    this.roll = 0;
    this.pitchVel = 0;
    this.rollVel = 0;
    this.stuckTimer = 0;
    this.canNudge = false;
  }

  _updateBasis() {
    this._euler.set(this.pitch, this.yaw, this.roll, 'YXZ');
    this._quat.setFromEuler(this._euler);
    this._right.set(1, 0, 0).applyQuaternion(this._quat).normalize();
    this._up.set(0, 1, 0).applyQuaternion(this._quat).normalize();
    this._fwd.set(0, 0, 1).applyQuaternion(this._quat).normalize();
  }

  step(dt, input, terrain, dust, callbacks = {}) {
    const safeDt = Math.min(dt, 0.05);
    this._accumulator += safeDt;

    // Fuel consumption & nitro decay outside fixed loop
    if (!this.isDriverDead) {
      const burnRate = (input.gas ? 1.0 : 0.42) * (this.nitroTimer > 0 ? 1.4 : 1.0);
      this.fuelSeconds = Math.max(0, this.fuelSeconds - safeDt * burnRate);
      if (this.fuelSeconds <= this.maxFuelSeconds * 0.2 && !this.lowFuelWarned) {
        this.lowFuelWarned = true;
        if (callbacks.onLowFuel) callbacks.onLowFuel();
      } else if (this.fuelSeconds > this.maxFuelSeconds * 0.25) {
        this.lowFuelWarned = false;
      }
      if (this.nitroTimer > 0) this.nitroTimer = Math.max(0, this.nitroTimer - safeDt);
    }

    while (this._accumulator >= FIXED_DT) {
      this._substep(FIXED_DT, input, terrain, dust, callbacks);
      this._accumulator -= FIXED_DT;
    }

    // Smooth G-force accelerations for driver ragdoll animation
    const invDt = safeDt > 0.001 ? 1 / safeDt : 60;
    this.accelFwd = THREE.MathUtils.lerp(this.accelFwd, (this.forwardSpeed - this._prevSpeedFwd) * invDt, 0.25);
    this.accelLat = THREE.MathUtils.lerp(this.accelLat, (this.latSpeed - this._prevSpeedLat) * invDt, 0.25);
    this.accelVert = THREE.MathUtils.lerp(this.accelVert, (this.vel.y - this._prevVelY) * invDt, 0.25);
    this._prevSpeedFwd = this.forwardSpeed;
    this._prevSpeedLat = this.latSpeed;
    this._prevVelY = this.vel.y;

    // Update pickups in world space
    if (terrain && !this.isDriverDead) {
      this._checkPickups(terrain, callbacks);
    }

    // Distance & score progression (+Z forward track)
    const distNow = Math.max(0, Math.floor(this.pos.z - 2.0));
    if (distNow > this.distanceMeters) {
      this.score += (distNow - this.distanceMeters) * 5;
      this.distanceMeters = distNow;
    }

    // Stuck detection
    if (!this.isDriverDead && Math.abs(this.forwardSpeed) < 1.1 && this.fuelSeconds > 0 && (input.gas || input.brake || this._up.y < 0.72)) {
      this.stuckTimer += safeDt;
      if (this.stuckTimer >= STUCK_WAIT_SECONDS) this.canNudge = true;
    } else if (Math.abs(this.forwardSpeed) > 2.2) {
      this.stuckTimer = 0;
      this.canNudge = false;
    }

    if (!this.isDriverDead && this.fuelSeconds <= 0 && Math.abs(this.forwardSpeed) < 0.55) {
      if (callbacks.onOutOfFuel) callbacks.onOutOfFuel();
    }
  }

  _substep(dt, input, terrain, dust, callbacks) {
    const s = this.spec;
    this._updateBasis();

    const biome = getBiomeAtDistance(this.distanceMeters);
    const halfWB = s.wheelbase * 0.5;
    const halfTW = s.trackWidth * 0.5;
    const mountY = 0.12;
    const maxComp = s.restLength + 0.14;

    const kWheel = s.springStiffness * 0.062;
    const dWheel = s.damping * 0.25;

    let totalNormalY = 0;
    let pitchTorque = 0;
    let rollTorque = 0;
    let groundedCount = 0;

    // 4 Independent corners: FL(+X,+Z), FR(-X,+Z), RL(+X,-Z), RR(-X,-Z)
    const corners = [
      [+halfTW, +halfWB, +1, +1],
      [-halfTW, +halfWB, -1, +1],
      [+halfTW, -halfWB, +1, -1],
      [-halfTW, -halfWB, -1, -1],
    ];

    for (let i = 0; i < 4; i++) {
      const [lx, lz, xSign, zSign] = corners[i];
      this._mountPos.copy(this.pos)
        .addScaledVector(this._right, lx)
        .addScaledVector(this._up, mountY)
        .addScaledVector(this._fwd, lz);

      const gy = terrain.sampleHeight(this._mountPos.x, this._mountPos.z);
      // Full-droop bottom of tire relative to mountY
      const droopReach = s.restLength + s.wheelRadius;
      const rayHeight = this._mountPos.y - gy;
      const penetration = droopReach - rayHeight;

      this.prevWheelComp[i] = this.wheelComp[i];
      if (penetration > 0 && this._up.y > 0.15) {
        const clampedComp = clamp(penetration, 0, maxComp);
        this.wheelComp[i] = clampedComp;
        this.wheelGround[i] = true;
        groundedCount++;

        const compVel = clamp((clampedComp - this.prevWheelComp[i]) / dt, -14, 14);
        let springForce = clampedComp * kWheel + compVel * dWheel;

        // Progressive bump-stop if heavy landing exceeds full arch travel
        if (penetration > maxComp) {
          springForce += (penetration - maxComp) * kWheel * 2.8;
        }
        springForce = Math.max(0, springForce);

        totalNormalY += springForce;
        // Front (+Z) pushing up pitches nose UP (negative pitch angle in YXZ)
        pitchTorque -= springForce * zSign * 0.56;
        // Left (+X) pushing up leans body RIGHT (positive roll angle in YXZ)
        rollTorque += springForce * xSign * 0.62;
      } else {
        // Unloaded wheel extends smoothly down inside arch
        this.wheelComp[i] = THREE.MathUtils.lerp(this.wheelComp[i], 0, dt * 16);
        this.wheelGround[i] = false;
      }
    }

    // Gravity vs integrated suspension support
    const netAccelY = (totalNormalY / s.mass) - GRAVITY;
    this.vel.y += netAccelY * dt;

    // Ground road slope alignment + longitudinal/lateral decomposition
    this.forwardSpeed = this.vel.x * this._fwd.x + this.vel.z * this._fwd.z;
    this.latSpeed = this.vel.x * this._right.x + this.vel.z * this._right.z;

    const canPower = !this.isDriverDead && this.fuelSeconds > 0;
    const throttle = canPower && input.gas ? 1 : 0;
    const brake = !this.isDriverDead && input.brake ? 1 : 0;
    this.isBraking = brake > 0;

    // Smooth steering input (+1 left -> +X, -1 right -> -X)
    const steerTarget = !this.isDriverDead ? (input.steerLeft ? 1 : 0) - (input.steerRight ? 1 : 0) : 0;
    const speedSteerScale = clamp(1.0 - Math.abs(this.forwardSpeed) / 72, 0.38, 1.0);
    this.steerAngle = THREE.MathUtils.lerp(this.steerAngle, steerTarget * 0.42 * speedSteerScale, dt * 11);

    if (groundedCount > 0) {
      // Landing shock detection + stunt resolution
      if (this.wasAirborne && this.airtime > 0.35) {
        const impact = Math.abs(Math.min(0, this.vel.y));
        if (callbacks.onLanding) callbacks.onLanding(impact);
        if (Math.abs(this.airPitchAccum) >= Math.PI * 1.45) {
          const completed = Math.max(1, Math.round(Math.abs(this.airPitchAccum) / (Math.PI * 1.8)));
          this.flips += completed;
          this.combo += completed;
          const pts = 450 * completed * Math.min(4, this.combo);
          this.score += pts;
          if (callbacks.onStunt) callbacks.onStunt(`FLIP x${completed}! +${pts}`, this.combo);
        } else if (this.airtime > 0.85 && Math.abs(this.roll) < 0.25 && Math.abs(this.pitch) < 0.38) {
          this.score += 180;
          if (callbacks.onStunt) callbacks.onStunt('BIG AIR! +180', 1);
        }
      }
      this.wasAirborne = false;
      this.airtime = 0;
      this.airPitchAccum = 0;

      // Sample center ground normal for authentic slope resistance/gravity slide
      terrain.sampleSurfaceNormal(this.pos.x, this.pos.z, this._normal);
      const slopeFwd = this._normal.x * this._fwd.x + this._normal.z * this._fwd.z;
      const grip = clamp(s.friction * biome.friction * (groundedCount / 4), 0.35, 2.6);

      // Drive force (Nitro boost multiplies top speed & acceleration)
      const nitroMult = this.nitroTimer > 0 ? 1.42 : 1.0;
      const topSpd = s.topSpeed * nitroMult;

      let longAccel = slopeFwd * GRAVITY * 0.92;
      if (throttle > 0) {
        const headroom = clamp(1.0 - Math.max(0, this.forwardSpeed) / topSpd, 0.12, 1.0);
        const drive = (s.torque / s.mass) * grip * 0.85 * headroom * nitroMult;
        longAccel += drive;
        // Dynamic Acceleration Rear Squat (compresses rear, lifts nose slightly!)
        pitchTorque -= (drive * 0.26) / s.mass;
      }

      if (brake > 0) {
        if (this.forwardSpeed > 1.2) {
          const brkForce = 28.0 * grip;
          longAccel -= brkForce;
          // Dynamic Braking Front Dive (dives nose forward into front suspension!)
          pitchTorque += (brkForce * 0.25) / s.mass;
        } else if (canPower) {
          // Reverse gear
          longAccel -= 12.0 * grip * clamp(1.0 - Math.max(0, -this.forwardSpeed) / 11, 0, 1);
        }
      }

      // Rolling resistance + aero drag
      longAccel -= this.forwardSpeed * (0.14 + Math.abs(this.forwardSpeed) * 0.0045);
      this.forwardSpeed += longAccel * dt;

      // Steering yaw kinematics + cornering body roll
      const speedTurnFactor = clamp(Math.abs(this.forwardSpeed) / 4.2, 0, 1) * (this.forwardSpeed >= -0.2 ? 1 : -1);
      const desiredYawRate = this.steerAngle * 2.55 * speedTurnFactor * grip;
      this.yawRate = THREE.MathUtils.lerp(this.yawRate, desiredYawRate, dt * 10);
      this.yaw += this.yawRate * dt;

      // Lateral tire grip eliminates drifting uncontrollably while preserving weighty body roll
      const centLatAccel = this.forwardSpeed * this.yawRate;
      this.latSpeed = THREE.MathUtils.lerp(this.latSpeed, 0, Math.min(1, dt * 7.8 * grip));
      rollTorque += clamp(centLatAccel * 0.42, -9.0, 9.0);

      // Gentle road alignment helper when NOT manually steering sharply (keeps arcade flow crisp)
      if (steerTarget === 0 && Math.abs(this.forwardSpeed) > 3.5) {
        const aheadX = terrain.sampleRoadCenterX(this.pos.z + 10.0);
        const targetHeading = Math.atan2(aheadX - this.pos.x, 10.0) * 0.55;
        this.yaw += wrapAngle(targetHeading - this.yaw) * dt * 0.85;
      }

      // Reconstruct horizontal world velocity from updated basis
      this._updateBasis();
      this.vel.x = this._fwd.x * this.forwardSpeed + this._right.x * this.latSpeed;
      this.vel.z = this._fwd.z * this.forwardSpeed + this._right.z * this.latSpeed;

      // Integrate suspension pitch & roll with crisp damping (no ping-pong bounce)
      this.pitchVel = (this.pitchVel + (pitchTorque / Math.max(0.65, s.mass)) * dt) * Math.exp(-9.2 * dt);
      this.rollVel = (this.rollVel + (rollTorque / Math.max(0.65, s.mass)) * dt) * Math.exp(-10.5 * dt);
      this.pitch = clamp(this.pitch + this.pitchVel * dt, -1.1, 1.1);
      this.roll = clamp(this.roll + this.rollVel * dt, -1.25, 1.25);
    } else {
      // Airborne state: weighted mid-air pitch flips + drag
      this.wasAirborne = true;
      this.airtime += dt;

      const airCtrl = s.airPitchPower * (this.isDriverDead ? 0.1 : 1.0);
      if (throttle > 0) this.pitchVel -= airCtrl * 0.72 * dt; // Backflip
      if (brake > 0) this.pitchVel += airCtrl * 0.72 * dt;    // Frontflip
      if (steerTarget !== 0) {
        this.rollVel -= steerTarget * 3.8 * dt;
        this.yawRate = THREE.MathUtils.lerp(this.yawRate, steerTarget * 0.9, dt * 3);
        this.yaw += this.yawRate * dt;
      }

      this.pitchVel *= Math.exp(-1.15 * dt);
      this.rollVel *= Math.exp(-2.8 * dt);
      const dPitch = this.pitchVel * dt;
      this.pitch = wrapAngle(this.pitch + dPitch);
      this.roll = wrapAngle(this.roll + this.rollVel * dt);
      this.airPitchAccum += dPitch;

      this.vel.x *= Math.exp(-0.08 * dt);
      this.vel.z *= Math.exp(-0.08 * dt);
    }

    // Advance position & prevent driving behind start barrier or off-track void
    this.pos.addScaledVector(this.vel, dt);
    if (this.pos.z < -2.0) {
      this.pos.z = -2.0;
      this.vel.z = Math.max(0, this.vel.z);
    }

    // Soft off-road terrain berm keeps car inside track shoulder zone
    const roadX = terrain.sampleRoadCenterX(this.pos.z);
    const latOffset = this.pos.x - roadX;
    if (Math.abs(latOffset) > 13.5) {
      const sign = Math.sign(latOffset);
      this.pos.x = roadX + sign * 13.5;
      this.vel.x = -sign * Math.abs(this.vel.x) * 0.35;
      this.yaw = THREE.MathUtils.lerp(this.yaw, -sign * 0.25, dt * 8);
    }

    // Continuous-CD floor clamp: chassis pan never tunnels beneath ground
    const centerGroundY = terrain.sampleHeight(this.pos.x, this.pos.z);
    const minPanY = centerGroundY + 0.28;
    if (this.pos.y < minPanY) {
      const impact = Math.abs(Math.min(0, this.vel.y));
      this.pos.y = minPanY;
      this.vel.y = Math.max(0, -this.vel.y * 0.14);
      if (impact > 11.5) this.pitchVel *= 0.6;
    }

    // Recompute basis after position/angle integration & check driver exposed head!
    this._updateBasis();
    if (!this.isDriverDead) {
      this._checkHeadCollision(terrain, callbacks);
    }

    // Emit 3D rear-wheel dirt/dust/snow particles when driving fast or accelerating
    if (dust && !this.isDriverDead && (groundedCount > 0)) {
      this._dustTimer += dt;
      const emitInterval = throttle > 0 ? 0.022 : (Math.abs(this.forwardSpeed) > 8 ? 0.055 : 999);
      if (this._dustTimer >= emitInterval && (throttle > 0 || Math.abs(this.forwardSpeed) > 6)) {
        this._dustTimer = 0;
        const dustColor = biome.id === 'arctic' ? 0xe0f7fa : biome.id === 'desert' ? 0xe6a15c : 0x795548;
        for (let r = 2; r <= 3; r++) {
          if (!this.wheelGround[r]) continue;
          const signX = r === 2 ? 1 : -1;
          const wx = this.pos.x + this._right.x * signX * halfTW - this._fwd.x * halfWB;
          const wz = this.pos.z + this._right.z * signX * halfTW - this._fwd.z * halfWB;
          const wy = terrain.sampleHeight(wx, wz) + 0.12;
          dust.emit(
            wx + (Math.random() - 0.5) * 0.25,
            wy,
            wz + (Math.random() - 0.5) * 0.25,
            -this._fwd.x * 3.5 + (Math.random() - 0.5) * 1.4,
            1.4 + Math.random() * 1.8,
            -this._fwd.z * 3.5 + (Math.random() - 0.5) * 1.4,
            this.nitroTimer > 0 ? 0x00e5ff : dustColor,
            this.nitroTimer > 0 ? 0.42 : 0.34,
            0.48
          );
        }
      }
    }
  }

  _checkHeadCollision(terrain, callbacks) {
    const isFormula = this.spec.id === 'formula';
    const seatX = isFormula ? 0.0 : this.spec.chassisWidth * 0.21;
    // Exact world coordinates of exposed protruding driver helmet inside open cabin
    this._headPos.copy(this.pos)
      .addScaledVector(this._right, seatX)
      .addScaledVector(this._up, 0.80)
      .addScaledVector(this._fwd, -0.18);

    const hx = this._headPos.x;
    const hy = this._headPos.y;
    const hz = this._headPos.z;
    const groundY = terrain.sampleHeight(hx, hz);

    // 1. Overhead arch / low toy bridge impact while airborne or on Monster truck
    for (let i = 0; i < terrain.overheads.length; i++) {
      const ov = terrain.overheads[i];
      if (hz >= ov.minZ - 0.25 && hz <= ov.maxZ + 0.25 && hx >= ov.minX && hx <= ov.maxX) {
        if (hy + 0.22 >= ov.minY && hy - 0.18 <= ov.maxY) {
          this._triggerNeckSnap('OVERHEAD BEAM IMPACT!', Math.sign(this.latSpeed || 1), -1, 1.35, callbacks);
          this.vel.multiplyScalar(0.32);
          return;
        }
      }
    }

    // 2. Rolled / flipped upside-down open convertible -> helmet slams ground!
    if (hy <= groundY + 0.22 || (this._up.y < 0.05 && hy <= groundY + 0.48)) {
      this.pos.y += (groundY + 0.24 - hy) * 0.5;
      this.vel.multiplyScalar(0.45);
      this.vel.y = Math.max(this.vel.y, 2.2);
      const latSign = Math.abs(this.roll) > 0.2 ? Math.sign(this.roll) : (Math.random() > 0.5 ? 1 : -1);
      this._triggerNeckSnap('ROLLOVER NECK SNAP!', latSign, this.forwardSpeed >= 0 ? 1 : -1, 1.15, callbacks);
    }
  }

  _triggerNeckSnap(reason, latDir, fwdDir, strength, callbacks) {
    if (this.isDriverDead) return;
    this.isDriverDead = true;
    this.deathReason = reason;
    this.isBraking = false;
    if (callbacks.onNeckSnap) callbacks.onNeckSnap(reason, latDir, fwdDir, strength);
  }

  _checkPickups(terrain, callbacks) {
    const px = this.pos.x;
    const py = this.pos.y;
    const pz = this.pos.z;
    const reachSq = 2.35 * 2.35;

    for (let i = 0; i < terrain.pickups.length; i++) {
      const p = terrain.pickups[i];
      if (p.collected) continue;
      const dx = p.x - px;
      const dy = p.baseY - py;
      const dz = p.z - pz;
      if (dx * dx + dy * dy + dz * dz <= reachSq) {
        p.collected = true;
        p.mesh.visible = false;
        if (p.type === 'coin') {
          this.score += 100;
          if (callbacks.onCoin) callbacks.onCoin(5);
        } else if (p.type === 'fuel') {
          this.fuelSeconds = this.maxFuelSeconds;
          this.nitroTimer = 3.0;
          this.score += 250;
          if (callbacks.onFuel) callbacks.onFuel();
        }
      }
    }
  }
}
