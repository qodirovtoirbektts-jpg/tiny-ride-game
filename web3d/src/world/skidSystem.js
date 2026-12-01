import * as THREE from 'three';

const SKID_POOL_SIZE = 240;

/**
 * Pooled InstancedMesh tire skid mark decals (zero per-frame heap allocations,
 * zero memory leaks across restarts/biome transitions).
 */
export class SkidMarkSystem {
  constructor(scene) {
    this.scene = scene;
    this.geo = new THREE.PlaneGeometry(0.30, 0.72);
    this.geo.rotateX(-Math.PI * 0.5);

    this.mat = new THREE.MeshBasicMaterial({
      color: '#14171c',
      transparent: true,
      opacity: 0.46,
      depthWrite: false,
      polygonOffset: true,
      polygonOffsetFactor: -2,
      polygonOffsetUnits: -2,
    });

    this.mesh = new THREE.InstancedMesh(this.geo, this.mat, SKID_POOL_SIZE);
    this.mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    this.mesh.frustumCulled = false;
    scene.add(this.mesh);

    this.cursor = 0;
    this._dirty = false;
    this._dummy = new THREE.Object3D();
    this._normal = new THREE.Vector3(0, 1, 0);
    this._fwd = new THREE.Vector3(0, 0, 1);
    this._right = new THREE.Vector3(1, 0, 0);
    this._rotMat = new THREE.Matrix4();

    this.reset();
  }

  reset() {
    this.cursor = 0;
    this._dummy.position.set(0, -999, 0);
    this._dummy.scale.set(0, 0, 0);
    this._dummy.updateMatrix();
    for (let i = 0; i < SKID_POOL_SIZE; i++) {
      this.mesh.setMatrixAt(i, this._dummy.matrix);
    }
    this.mesh.instanceMatrix.needsUpdate = true;
    this._dirty = false;
  }

  stamp(x, y, z, yaw, normalX, normalY, normalZ, widthScale = 1.0, lenScale = 1.0) {
    this._normal.set(normalX, Math.max(0.2, normalY), normalZ).normalize();
    this._fwd.set(Math.sin(yaw), 0, Math.cos(yaw));
    // Project forward direction onto terrain tangent plane
    const dot = this._fwd.dot(this._normal);
    this._fwd.addScaledVector(this._normal, -dot);
    if (this._fwd.lengthSq() < 1e-4) {
      this._fwd.set(0, 0, 1);
    } else {
      this._fwd.normalize();
    }
    this._right.crossVectors(this._normal, this._fwd).normalize();
    this._fwd.crossVectors(this._right, this._normal).normalize();

    this._rotMat.makeBasis(this._right, this._normal, this._fwd);
    this._dummy.quaternion.setFromRotationMatrix(this._rotMat);
    this._dummy.position.set(x + this._normal.x * 0.035, y + this._normal.y * 0.035, z + this._normal.z * 0.035);
    this._dummy.scale.set(widthScale, 1, lenScale);
    this._dummy.updateMatrix();

    this.mesh.setMatrixAt(this.cursor, this._dummy.matrix);
    this.cursor = (this.cursor + 1) % SKID_POOL_SIZE;
    this._dirty = true;
  }

  flush() {
    if (this._dirty) {
      this.mesh.instanceMatrix.needsUpdate = true;
      this._dirty = false;
    }
  }

  dispose() {
    this.scene.remove(this.mesh);
    this.geo.dispose();
    this.mat.dispose();
  }
}
