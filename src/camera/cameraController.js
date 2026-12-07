import * as THREE from 'three';
import { CAMERA_MODES } from '../config/catalog.js';
import { TUNNEL_CEILING_HEIGHT, TUNNEL_PORTAL_CLEARANCE } from '../world/tunnelSchedule.js';

/**
 * Multi-Camera Controller supporting seamless live switching (`CAM` button or `C` key):
 *  0: 3D CHASE — dynamic angled rear/side 3D perspective with speed & jump pullback
 *  1: COCKPIT — 1st-person driver POV inside open convertible over turning steering wheel;
 *               attached directly to driver eyeAnchor so neck-snap violently drops/tilts POV!
 *  2: HOOD CAM — close action camera mounted above/behind helmet watching front suspension
 */
export class CameraController {
  constructor(camera) {
    this.camera = camera;
    this.mode = 0; // 0: 3D CHASE, 1: COCKPIT, 2: HOOD CAM
    this.smoothPos = new THREE.Vector3(0, 4, -8);
    this.smoothLook = new THREE.Vector3(0, 1, 10);
    this.shakeTime = 0;
    this.shakeStrength = 0;
    this._crashZoom = 0;
    this._lastDriver = null;

    // Preallocated scratch vectors & quaternions
    this._desiredPos = new THREE.Vector3();
    this._desiredLook = new THREE.Vector3();
    this._eyePos = new THREE.Vector3();
    this._eyeQuat = new THREE.Quaternion();
    this._fwd = new THREE.Vector3();
    this._right = new THREE.Vector3();
    this._up = new THREE.Vector3();
    this._euler = new THREE.Euler(0, 0, 0, 'YXZ');
    this._quat = new THREE.Quaternion();
    this._axisY = new THREE.Vector3(0, 1, 0);
    this._headWorld = new THREE.Vector3();
  }

  getModeName() {
    return CAMERA_MODES[this.mode] || CAMERA_MODES[0];
  }

  cycleMode() {
    this.mode = (this.mode + 1) % CAMERA_MODES.length;
    return this.getModeName();
  }

  setMode(modeIndex) {
    this.mode = ((modeIndex % CAMERA_MODES.length) + CAMERA_MODES.length) % CAMERA_MODES.length;
    return this.getModeName();
  }

  addShake(strength = 0.35, duration = 0.25) {
    this.shakeStrength = Math.max(this.shakeStrength, strength);
    this.shakeTime = Math.max(this.shakeTime, duration);
  }

  snapImmediate(physics, model, terrain = null) {
    this._crashZoom = physics.isDriverDead ? 1 : 0;
    if (model && model.driver) {
      this._lastDriver = model.driver;
      model.driver.setHelmetVisible(this.mode !== 1);
    }
    this._updateTargetVectors(physics, model, terrain);
    if (this.mode === 1 && model && model.driver) {
      this.camera.position.copy(this._eyePos);
      this.camera.quaternion.copy(this._eyeQuat);
    } else {
      this.smoothPos.copy(this._desiredPos);
      this.smoothLook.copy(this._desiredLook);
      this.camera.position.copy(this.smoothPos);
      this.camera.lookAt(this.smoothLook);
    }
  }

  _updateTargetVectors(physics, model, terrain = null) {
    this._euler.set(physics.pitch, physics.yaw, physics.roll, 'YXZ');
    this._quat.setFromEuler(this._euler);
    this._fwd.set(0, 0, 1).applyQuaternion(this._quat).normalize();
    this._right.set(1, 0, 0).applyQuaternion(this._quat).normalize();
    this._up.set(0, 1, 0).applyQuaternion(this._quat).normalize();

    const speedRatio = Math.min(1.0, Math.abs(physics.forwardSpeed) / 36.0);
    const tunState = terrain?.getTunnelState ? terrain.getTunnelState(physics.pos.z) : null;
    const tunBlend = tunState ? Math.max(tunState.darkness, tunState.roadMask * 0.85) : 0;

    if (this.mode === 0) {
      // Mode 0: Steep Elevated Centered Rear-Top Chase (ducks smoothly inside mountain tunnels)
      const baseBack = THREE.MathUtils.lerp(4.55 + speedRatio * 0.60 + Math.min(1.4, physics.airtime * 0.85), 4.15, tunBlend);
      const baseHeight = THREE.MathUtils.lerp(3.15 + speedRatio * 0.30 + Math.min(0.95, physics.airtime * 0.65), 2.28, tunBlend);
      const baseSide = 0.0;

      const backDist = THREE.MathUtils.lerp(baseBack, 3.0, this._crashZoom);
      const heightOff = THREE.MathUtils.lerp(baseHeight, 1.75, this._crashZoom);
      const sideAngleOffset = THREE.MathUtils.lerp(baseSide, 1.4, this._crashZoom);
      const lookFwd = THREE.MathUtils.lerp(THREE.MathUtils.lerp(3.2, 4.8, tunBlend), 0.35, this._crashZoom);
      const lookY = THREE.MathUtils.lerp(0.35, 0.92, this._crashZoom);

      this._desiredPos.copy(physics.pos)
        .addScaledVector(this._fwd, -backDist)
        .addScaledVector(this._right, -sideAngleOffset);
      this._desiredPos.y += heightOff;

      this._desiredLook.copy(physics.pos)
        .addScaledVector(this._fwd, lookFwd);
      this._desiredLook.y += lookY;
    } else if (this.mode === 1 && model && model.driver) {
      // Mode 1: True 1st-Person Cockpit POV attached to driver helmet eyeAnchor!
      model.chassisGroup.updateMatrixWorld(true);
      model.driver.eyeAnchor.getWorldPosition(this._eyePos);

      // Compute forward-looking orientation from driver's headGroup world quaternion
      model.driver.headGroup.getWorldQuaternion(this._eyeQuat);
      // Note: model faces +Z, whereas Three.js PerspectiveCamera looks down -Z,
      // so rotate Y by PI around local head up axis to face forward +Z!
      this._quat.setFromAxisAngle(this._axisY, Math.PI);
      this._eyeQuat.multiply(this._quat);

      if (!physics.isDriverDead) {
        // Place camera at forward visor edge above windshield bar for clean road & hood sightline
        this._eyePos.addScaledVector(this._fwd, 0.22).addScaledVector(this._up, -0.02);
        this._euler.setFromQuaternion(this._eyeQuat, 'YXZ');
        this._euler.x = THREE.MathUtils.clamp(this._euler.x - 0.08, -0.50, 0.38);
        this._euler.z = THREE.MathUtils.clamp(this._euler.z * 0.72, -0.55, 0.55);
        this._eyeQuat.setFromEuler(this._euler);
      }
    } else {
      // Mode 2: Close Hood / Action Cam watching front suspension & windshield from above helmet
      if (model && model.hoodCamAnchor) {
        model.chassisGroup.updateMatrixWorld(true);
        model.hoodCamAnchor.getWorldPosition(this._desiredPos);
      } else {
        this._desiredPos.copy(physics.pos)
          .addScaledVector(this._fwd, -0.95)
          .addScaledVector(this._up, 1.48);
      }
      this._desiredLook.copy(physics.pos)
        .addScaledVector(this._fwd, 11.0)
        .addScaledVector(this._up, 0.25);
    }
  }

  update(dt, physics, model, terrain) {
    const safeDt = Math.min(dt, 0.05);
    this._crashZoom = THREE.MathUtils.lerp(this._crashZoom, physics.isDriverDead ? 1 : 0, safeDt * 4.5);

    if (model && model.driver) {
      this._lastDriver = model.driver;
      model.driver.setHelmetVisible(this.mode !== 1);
    }

    this._updateTargetVectors(physics, model, terrain);

    // Dynamic FOV rush on acceleration & nitro
    const targetFov = this.mode === 1 ? 78 : (66 + Math.min(10, Math.abs(physics.forwardSpeed) * 0.26));
    if (Math.abs(this.camera.fov - targetFov) > 0.1) {
      this.camera.fov = THREE.MathUtils.lerp(this.camera.fov, targetFov, safeDt * 6);
      this.camera.updateProjectionMatrix();
    }

    if (this.mode === 1 && model && model.driver) {
      // Direct head-linked camera so neck-snap violently drops & tilts sideways!
      this.camera.position.copy(this._eyePos);
      this.camera.quaternion.copy(this._eyeQuat);
    } else {
      const followRate = this.mode === 2 ? 18.0 : 8.5;
      const lerpAmt = 1 - Math.exp(-followRate * safeDt);
      const yFollowAmt = 1 - Math.exp(-(this.mode === 2 ? 14.0 : 6.8) * safeDt);
      this.smoothPos.x = THREE.MathUtils.lerp(this.smoothPos.x, this._desiredPos.x, lerpAmt);
      this.smoothPos.z = THREE.MathUtils.lerp(this.smoothPos.z, this._desiredPos.z, lerpAmt);
      this.smoothPos.y = THREE.MathUtils.lerp(this.smoothPos.y, this._desiredPos.y, yFollowAmt);
      this.smoothLook.lerp(this._desiredLook, lerpAmt);

      // Keep external cameras safely above terrain surface and inside tunnel vault clearance
      if (terrain) {
        const minCamY = terrain.sampleHeight(this.smoothPos.x, this.smoothPos.z) + 1.15;
        if (this.smoothPos.y < minCamY) this.smoothPos.y = minCamY;
        const camTun = terrain.getTunnelState ? terrain.getTunnelState(this.smoothPos.z) : null;
        if (camTun && (camTun.inside || camTun.roadMask > 0.35)) {
          const cx = terrain.sampleRoadCenterX(this.smoothPos.z);
          const roadY = terrain.sampleHeight(cx, this.smoothPos.z);
          const ceilingCap = roadY + Math.min(TUNNEL_CEILING_HEIGHT - 1.25, TUNNEL_PORTAL_CLEARANCE - 0.75);
          if (this.smoothPos.y > ceilingCap) this.smoothPos.y = ceilingCap;
        }
      }

      this.camera.position.copy(this.smoothPos);
      this.camera.lookAt(this.smoothLook);
    }

    // Apply impact camera shake cleanly
    if (this.shakeTime > 0) {
      this.shakeTime = Math.max(0, this.shakeTime - safeDt);
      const decay = this.shakeTime > 0 ? this.shakeStrength * (this.shakeTime / 0.28) : 0;
      this.camera.position.x += (Math.random() - 0.5) * decay;
      this.camera.position.y += (Math.random() - 0.5) * decay;
      if (this.shakeTime <= 0) this.shakeStrength = 0;
    }
  }

  /**
   * Orbit showroom camera around selected vehicle in Main Menu garage.
   */
  updateMenuOrbit(timeSec, modelPos, model) {
    const drv = model?.driver || this._lastDriver;
    if (drv) drv.setHelmetVisible(true);
    const r = 5.4;
    const angle = timeSec * 0.42 + 0.55;
    if (Math.abs(this.camera.fov - 50) > 0.1) {
      this.camera.fov = 50;
      this.camera.updateProjectionMatrix();
    }
    this.camera.position.set(
      modelPos.x + Math.sin(angle) * r,
      modelPos.y + 1.95,
      modelPos.z + Math.cos(angle) * r
    );
    this.camera.lookAt(modelPos.x, modelPos.y + 0.55, modelPos.z + 0.15);
  }
}
