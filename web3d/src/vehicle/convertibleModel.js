import * as THREE from 'three';
import { getEffectiveStats } from '../config/catalog.js';
import { DriverRagdoll } from './driverRagdoll.js';

/**
 * Builds and animates an open-top 3D convertible vehicle with visible cabin interior
 * (turning steering wheel, dashboard dials, bucket seats, gear shifter, windshield frame),
 * working headlights/brake lights, independent 4-wheel suspension struts & coil springs,
 * and protruding DriverRagdoll.
 */
export class ConvertibleCarModel {
  constructor(vehicleId = 'buggy', upgrades = {}) {
    this.spec = getEffectiveStats(vehicleId, upgrades);
    this.root = new THREE.Group();
    this.chassisGroup = new THREE.Group();
    this.root.add(this.chassisGroup);

    this._geos = [];
    this._mats = [];
    this._texs = [];
    this.wheels = []; // [FL, FR, RL, RR]
    this.wheelSpinAngle = 0;

    // Cockpit anchor relative to chassis
    this.hoodCamAnchor = new THREE.Object3D();

    this._buildConvertible();
  }

  _trackGeo(g) { this._geos.push(g); return g; }
  _trackMat(m) { this._mats.push(m); return m; }
  _trackTex(t) { this._texs.push(t); return t; }

  _createDashTexture() {
    const canvas = document.createElement('canvas');
    canvas.width = 256;
    canvas.height = 96;
    const ctx = canvas.getContext('2d');
    ctx.fillStyle = '#11161d';
    ctx.fillRect(0, 0, 256, 96);

    // Two analog circular dials + center telemetry screen
    const drawDial = (cx, cy, r, label, accent) => {
      ctx.beginPath();
      ctx.arc(cx, cy, r, 0, Math.PI * 2);
      ctx.fillStyle = '#070b10';
      ctx.fill();
      ctx.lineWidth = 4;
      ctx.strokeStyle = accent;
      ctx.stroke();

      ctx.strokeStyle = '#90a4ae';
      ctx.lineWidth = 2;
      for (let i = 0; i <= 8; i++) {
        const a = Math.PI * 0.78 + (i / 8) * Math.PI * 1.44;
        ctx.beginPath();
        ctx.moveTo(cx + Math.cos(a) * (r - 9), cy + Math.sin(a) * (r - 9));
        ctx.lineTo(cx + Math.cos(a) * (r - 3), cy + Math.sin(a) * (r - 3));
        ctx.stroke();
      }
      ctx.fillStyle = '#cfd8dc';
      ctx.font = 'bold 10px sans-serif';
      ctx.textAlign = 'center';
      ctx.fillText(label, cx, cy + 16);
    };

    drawDial(54, 48, 34, 'KM/H', '#4fc3f7');
    drawDial(202, 48, 34, 'RPM', '#ff7043');

    ctx.fillStyle = '#0d2229';
    ctx.fillRect(98, 22, 60, 52);
    ctx.strokeStyle = '#00e5ff';
    ctx.lineWidth = 2;
    ctx.strokeRect(98, 22, 60, 52);
    ctx.fillStyle = '#00e676';
    ctx.font = 'bold 11px sans-serif';
    ctx.textAlign = 'center';
    ctx.fillText('TURBO', 128, 44);
    ctx.fillStyle = '#ffca28';
    ctx.fillText('ACTIVE', 128, 60);

    const tex = this._trackTex(new THREE.CanvasTexture(canvas));
    tex.colorSpace = THREE.SRGBColorSpace;
    return tex;
  }

  _buildConvertible() {
    const s = this.spec;
    const isFormula = s.id === 'formula';
    const seatX = isFormula ? 0.0 : s.chassisWidth * 0.21;

    const paintMat = this._trackMat(new THREE.MeshStandardMaterial({
      color: s.primaryColor, metalness: 0.48, roughness: 0.24,
    }));
    const accentMat = this._trackMat(new THREE.MeshStandardMaterial({
      color: s.accentColor, metalness: 0.42, roughness: 0.28,
    }));
    const darkMetalMat = this._trackMat(new THREE.MeshStandardMaterial({
      color: '#1e242b', metalness: 0.65, roughness: 0.35,
    }));
    const interiorMat = this._trackMat(new THREE.MeshStandardMaterial({
      color: '#26292e', roughness: 0.85,
    }));
    const seatMat = this._trackMat(new THREE.MeshStandardMaterial({
      color: '#373b42', roughness: 0.72,
    }));
    const chromeMat = this._trackMat(new THREE.MeshStandardMaterial({
      color: '#e0e6ed', metalness: 0.92, roughness: 0.14,
    }));
    const glassMat = this._trackMat(new THREE.MeshPhysicalMaterial({
      color: '#b3e5fc', transparent: true, opacity: 0.24, roughness: 0.08, metalness: 0.1, side: THREE.DoubleSide,
    }));
    const headlightMat = this._trackMat(new THREE.MeshStandardMaterial({
      color: '#fffde7', emissive: '#fff59d', emissiveIntensity: 1.5, roughness: 0.15,
    }));
    this.brakeMat = this._trackMat(new THREE.MeshStandardMaterial({
      color: '#ff1744', emissive: '#d50000', emissiveIntensity: 0.45, roughness: 0.2,
    }));

    const L = s.chassisLength;
    const W = s.chassisWidth;
    const noseZ = L * 0.5;
    const tailZ = -L * 0.5;

    // 1. Open-top Convertible Lower Floor Pan & Underbody Frame
    const floorPan = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(W * 0.94, 0.14, L * 0.92)), darkMetalMat);
    floorPan.position.set(0, -0.04, 0);
    floorPan.castShadow = true;
    floorPan.receiveShadow = true;
    this.chassisGroup.add(floorPan);

    // Sculpted Hood (+Z front section)
    const hoodLen = L * 0.36;
    const hood = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(W * (isFormula ? 0.68 : 0.96), 0.32, hoodLen)), paintMat);
    hood.position.set(0, 0.18, noseZ - hoodLen * 0.5 - 0.05);
    hood.rotation.x = 0.055; // Slight forward slope so driver sees hood clearly
    hood.castShadow = true;
    hood.receiveShadow = true;
    this.chassisGroup.add(hood);

    // Hood accent racing stripe
    const hoodStripe = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(W * 0.22, 0.02, hoodLen * 0.94)), accentMat);
    hoodStripe.position.set(0, 0.345, noseZ - hoodLen * 0.5 - 0.04);
    hoodStripe.rotation.x = 0.055;
    this.chassisGroup.add(hoodStripe);

    // Front Bumper & Grille
    const bumper = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(W * (isFormula ? 0.9 : 1.02), 0.20, 0.24)), darkMetalMat);
    bumper.position.set(0, 0.04, noseZ + 0.02);
    bumper.castShadow = true;
    this.chassisGroup.add(bumper);

    const grille = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(W * 0.46, 0.14, 0.08)), chromeMat);
    grille.position.set(0, 0.17, noseZ - 0.02);
    this.chassisGroup.add(grille);

    // Working Headlights
    const hlGeo = this._trackGeo(new THREE.CylinderGeometry(0.11, 0.11, 0.08, 14));
    hlGeo.rotateX(Math.PI * 0.5);
    const hlX = W * 0.35;
    const hlL = new THREE.Mesh(hlGeo, headlightMat);
    hlL.position.set(hlX, 0.22, noseZ - 0.01);
    const hlR = new THREE.Mesh(hlGeo, headlightMat);
    hlR.position.set(-hlX, 0.22, noseZ - 0.01);
    this.chassisGroup.add(hlL, hlR);

    // Rear Trunk Deck (-Z rear section, totally open cabin in middle)
    const rearLen = L * 0.28;
    const rearDeck = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(W * 0.96, 0.38, rearLen)), paintMat);
    rearDeck.position.set(0, 0.22, tailZ + rearLen * 0.5 + 0.04);
    rearDeck.castShadow = true;
    rearDeck.receiveShadow = true;
    this.chassisGroup.add(rearDeck);

    // Optional sporty rear wing / spoiler on rally, cyber, formula
    if (s.id === 'rally' || s.id === 'cyber' || s.id === 'formula') {
      const pylonGeo = this._trackGeo(new THREE.BoxGeometry(0.06, 0.22, 0.14));
      const pL = new THREE.Mesh(pylonGeo, darkMetalMat);
      pL.position.set(W * 0.28, 0.50, tailZ + 0.16);
      const pR = new THREE.Mesh(pylonGeo, darkMetalMat);
      pR.position.set(-W * 0.28, 0.50, tailZ + 0.16);
      const wing = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(W * 1.04, 0.05, 0.28)), accentMat);
      wing.position.set(0, 0.62, tailZ + 0.12);
      wing.rotation.x = 0.08;
      wing.castShadow = true;
      this.chassisGroup.add(pL, pR, wing);
    }

    // Rear Bumper + Twin Chrome Exhaust + Working Brake Lights
    const rBumper = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(W * 1.0, 0.18, 0.22)), darkMetalMat);
    rBumper.position.set(0, 0.06, tailZ - 0.01);
    this.chassisGroup.add(rBumper);

    const blGeo = this._trackGeo(new THREE.BoxGeometry(0.28, 0.10, 0.06));
    const blL = new THREE.Mesh(blGeo, this.brakeMat);
    blL.position.set(W * 0.34, 0.26, tailZ + 0.03);
    const blR = new THREE.Mesh(blGeo, this.brakeMat);
    blR.position.set(-W * 0.34, 0.26, tailZ + 0.03);
    this.chassisGroup.add(blL, blR);

    const exGeo = this._trackGeo(new THREE.CylinderGeometry(0.05, 0.05, 0.16, 10));
    exGeo.rotateX(Math.PI * 0.5);
    const exL = new THREE.Mesh(exGeo, chromeMat);
    exL.position.set(W * 0.22, 0.02, tailZ - 0.11);
    const exR = new THREE.Mesh(exGeo, chromeMat);
    exR.position.set(-W * 0.22, 0.02, tailZ - 0.11);
    this.chassisGroup.add(exL, exR);

    // Open Cabin Low Side Doors (open-top convertible beltline)
    const cabinLen = L * 0.42;
    const cabinCenterZ = noseZ - hoodLen - cabinLen * 0.48;
    const doorGeo = this._trackGeo(new THREE.BoxGeometry(0.11, 0.34, cabinLen));
    const leftDoor = new THREE.Mesh(doorGeo, paintMat);
    leftDoor.position.set(W * 0.45, 0.18, cabinCenterZ);
    leftDoor.castShadow = true;
    const rightDoor = new THREE.Mesh(doorGeo, paintMat);
    rightDoor.position.set(-W * 0.45, 0.18, cabinCenterZ);
    rightDoor.castShadow = true;
    this.chassisGroup.add(leftDoor, rightDoor);

    // Interior Cabin Floor & Transmission Tunnel + Gear Shifter
    const tunnel = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(0.18, 0.15, cabinLen * 0.92)), interiorMat);
    tunnel.position.set(0, 0.06, cabinCenterZ);
    this.chassisGroup.add(tunnel);

    const shifterBoot = new THREE.Mesh(this._trackGeo(new THREE.CylinderGeometry(0.035, 0.05, 0.08, 10)), interiorMat);
    shifterBoot.position.set(0, 0.16, cabinCenterZ + 0.12);
    const shifterStick = new THREE.Mesh(this._trackGeo(new THREE.CylinderGeometry(0.012, 0.012, 0.16, 8)), chromeMat);
    shifterStick.position.set(0, 0.24, cabinCenterZ + 0.11);
    shifterStick.rotation.x = -0.15;
    const shifterKnob = new THREE.Mesh(this._trackGeo(new THREE.SphereGeometry(0.032, 10, 8)), accentMat);
    shifterKnob.position.set(0, 0.32, cabinCenterZ + 0.10);
    this.chassisGroup.add(shifterBoot, shifterStick, shifterKnob);

    // Bucket Seats (Driver + Passenger, or Single Center for Formula)
    const buildSeat = (xPos) => {
      const sg = new THREE.Group();
      sg.position.set(xPos, 0.06, cabinCenterZ - 0.12);
      const cushion = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(0.42, 0.09, 0.44)), seatMat);
      cushion.position.set(0, 0.04, 0.04);
      const back = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(0.40, 0.48, 0.09)), seatMat);
      back.position.set(0, 0.26, -0.15);
      back.rotation.x = -0.18;
      back.castShadow = true;
      const bolsterL = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(0.06, 0.38, 0.14)), accentMat);
      bolsterL.position.set(0.20, 0.23, -0.10);
      bolsterL.rotation.x = -0.18;
      const bolsterR = bolsterL.clone();
      bolsterR.position.x = -0.20;
      sg.add(cushion, back, bolsterL, bolsterR);
      this.chassisGroup.add(sg);
    };
    buildSeat(seatX);
    if (!isFormula) buildSeat(-seatX);

    // Dashboard, Glowing Telemetry Screen, Speedometer Needle & Steering Wheel
    const dashZ = cabinCenterZ + cabinLen * 0.44;
    const dash = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(W * 0.84, 0.28, 0.26)), interiorMat);
    dash.position.set(0, 0.28, dashZ);
    dash.castShadow = true;
    this.chassisGroup.add(dash);

    const dashScreenMat = this._trackMat(new THREE.MeshBasicMaterial({ map: this._createDashTexture() }));
    const dashPanel = new THREE.Mesh(this._trackGeo(new THREE.PlaneGeometry(0.62, 0.21)), dashScreenMat);
    dashPanel.position.set(seatX, 0.33, dashZ - 0.135);
    dashPanel.rotation.y = Math.PI;
    dashPanel.rotation.x = -0.15;
    this.chassisGroup.add(dashPanel);

    // Live analog speedometer needle
    this.speedNeedlePivot = new THREE.Group();
    this.speedNeedlePivot.position.set(seatX + 0.18, 0.33, dashZ - 0.14);
    this.speedNeedlePivot.rotation.y = Math.PI;
    const needleMesh = new THREE.Mesh(
      this._trackGeo(new THREE.BoxGeometry(0.012, 0.065, 0.008)),
      this._trackMat(new THREE.MeshBasicMaterial({ color: '#ff1744' }))
    );
    needleMesh.position.y = 0.028;
    this.speedNeedlePivot.add(needleMesh);
    this.chassisGroup.add(this.speedNeedlePivot);

    // Steering Column & Rotating 3D Sport Steering Wheel
    this.steeringPivot = new THREE.Group();
    this.steeringPivot.position.set(seatX, 0.38, dashZ - 0.22);
    this.steeringPivot.rotation.x = -0.38;

    const column = new THREE.Mesh(this._trackGeo(new THREE.CylinderGeometry(0.032, 0.038, 0.22, 10)), darkMetalMat);
    column.rotation.x = Math.PI * 0.5;
    column.position.z = 0.10;
    this.steeringPivot.add(column);

    this.steeringWheel = new THREE.Group();
    const wheelRim = new THREE.Mesh(this._trackGeo(new THREE.TorusGeometry(0.155, 0.022, 10, 24)), darkMetalMat);
    const wheelHub = new THREE.Mesh(this._trackGeo(new THREE.CylinderGeometry(0.042, 0.042, 0.03, 12)), chromeMat);
    wheelHub.rotation.x = Math.PI * 0.5;
    const spokeH = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(0.28, 0.026, 0.016)), chromeMat);
    const spokeV = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(0.026, 0.14, 0.016)), chromeMat);
    spokeV.position.y = -0.07;
    const topMarker = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(0.028, 0.048, 0.05)), accentMat);
    topMarker.position.y = 0.155;
    this.steeringWheel.add(wheelRim, wheelHub, spokeH, spokeV, topMarker);
    this.steeringPivot.add(this.steeringWheel);
    this.chassisGroup.add(this.steeringPivot);

    // Convertible Windshield Frame + Side Mirrors + Rear Roll Bar (Open top!)
    const wsZ = dashZ + 0.06;
    const pillarGeo = this._trackGeo(new THREE.BoxGeometry(0.055, 0.44, 0.055));
    const apL = new THREE.Mesh(pillarGeo, chromeMat);
    apL.position.set(W * 0.44, 0.55, wsZ - 0.10);
    apL.rotation.x = -0.52;
    const apR = new THREE.Mesh(pillarGeo, chromeMat);
    apR.position.set(-W * 0.44, 0.55, wsZ - 0.10);
    apR.rotation.x = -0.52;
    const topBar = new THREE.Mesh(this._trackGeo(new THREE.BoxGeometry(W * 0.92, 0.05, 0.06)), chromeMat);
    topBar.position.set(0, 0.72, wsZ - 0.21);
    const glass = new THREE.Mesh(this._trackGeo(new THREE.PlaneGeometry(W * 0.84, 0.42)), glassMat);
    glass.position.set(0, 0.55, wsZ - 0.10);
    glass.rotation.x = -0.52;
    this.chassisGroup.add(apL, apR, topBar, glass);

    // Side mirrors
    const mirrorGeo = this._trackGeo(new THREE.BoxGeometry(0.14, 0.08, 0.08));
    const mirL = new THREE.Mesh(mirrorGeo, paintMat);
    mirL.position.set(W * 0.54, 0.42, wsZ - 0.02);
    const mirR = new THREE.Mesh(mirrorGeo, paintMat);
    mirR.position.set(-W * 0.54, 0.42, wsZ - 0.02);
    this.chassisGroup.add(mirL, mirR);

    // Chrome Rear Convertible Roll Hoops (clearly behind driver so head still sticks above!)
    const rollHoopGeo = this._trackGeo(new THREE.TorusGeometry(0.18, 0.028, 10, 18, Math.PI));
    const hoopL = new THREE.Mesh(rollHoopGeo, chromeMat);
    hoopL.position.set(seatX, 0.42, cabinCenterZ - 0.34);
    this.chassisGroup.add(hoopL);
    if (!isFormula) {
      const hoopR = new THREE.Mesh(rollHoopGeo, chromeMat);
      hoopR.position.set(-seatX, 0.42, cabinCenterZ - 0.34);
      this.chassisGroup.add(hoopR);
    }

    // Exposed Driver with protruding helmet sitting high in convertible seat
    this.driver = new DriverRagdoll(s.accentColor);
    this.driver.root.position.set(seatX, 0.12, cabinCenterZ - 0.06);
    this.chassisGroup.add(this.driver.root);

    // Close Hood / Action Cam mounted just behind/above helmet looking over hood & front suspension
    this.hoodCamAnchor.position.set(seatX * 0.3, 1.38, cabinCenterZ - 0.85);
    this.chassisGroup.add(this.hoodCamAnchor);

    // Independent 4-Wheel Spring-Damper Assemblies (FL, FR, RL, RR)
    const halfWB = s.wheelbase * 0.5;
    const halfTW = s.trackWidth * 0.5;
    const mountY = 0.12;
    this._buildWheelAssembly(+halfTW, mountY, +halfWB, true, accentMat, darkMetalMat, chromeMat);  // 0: FL
    this._buildWheelAssembly(-halfTW, mountY, +halfWB, true, accentMat, darkMetalMat, chromeMat);  // 1: FR
    this._buildWheelAssembly(+halfTW, mountY, -halfWB, false, accentMat, darkMetalMat, chromeMat); // 2: RL
    this._buildWheelAssembly(-halfTW, mountY, -halfWB, false, accentMat, darkMetalMat, chromeMat); // 3: RR
  }

  _buildWheelAssembly(mountX, mountY, mountZ, isFront, accentMat, darkMetalMat, chromeMat) {
    const s = this.spec;
    const sign = mountX >= 0 ? 1 : -1;
    const innerX = sign * (s.chassisWidth * 0.36);
    const armLen = Math.abs(mountX - innerX);
    const r = s.wheelRadius;
    const tireWidth = Math.max(0.28, r * 0.62);

    // Chassis upper strut mount
    const topAnchor = new THREE.Group();
    topAnchor.position.set(innerX, mountY + 0.28, mountZ);
    this.chassisGroup.add(topAnchor);

    // Swing A-arm pivoted at chassis inner rail
    const armPivot = new THREE.Group();
    armPivot.position.set(innerX, mountY - 0.08, mountZ);
    const armBar = new THREE.Mesh(
      this._trackGeo(new THREE.BoxGeometry(armLen, 0.055, 0.16)),
      darkMetalMat
    );
    armBar.position.set(sign * armLen * 0.5, 0, 0);
    armBar.castShadow = true;
    armPivot.add(armBar);
    this.chassisGroup.add(armPivot);

    // Visible Hydraulic Damper + Coil Spring spanning topAnchor -> wheel Hub
    const strutPivot = new THREE.Group();
    strutPivot.position.copy(topAnchor.position);
    const springGroup = new THREE.Group();

    const upperTube = new THREE.Mesh(this._trackGeo(new THREE.CylinderGeometry(0.042, 0.042, 0.28, 10)), chromeMat);
    upperTube.position.y = -0.14;
    const lowerPiston = new THREE.Mesh(this._trackGeo(new THREE.CylinderGeometry(0.026, 0.026, 0.36, 10)), darkMetalMat);
    lowerPiston.position.y = -0.32;

    // 4 Stacked glowing spring rings that squeeze together when compressed
    const coilRings = [];
    for (let i = 0; i < 4; i++) {
      const ring = new THREE.Mesh(this._trackGeo(new THREE.TorusGeometry(0.064, 0.015, 7, 14)), accentMat);
      ring.rotation.x = Math.PI * 0.5;
      ring.position.y = -0.12 - i * 0.075;
      springGroup.add(ring);
      coilRings.push(ring);
    }
    strutPivot.add(upperTube, lowerPiston, springGroup);
    this.chassisGroup.add(strutPivot);

    // Hub assembly moved vertically by suspension compression
    const hubPivot = new THREE.Group();
    hubPivot.position.set(mountX, mountY - s.restLength, mountZ);
    this.chassisGroup.add(hubPivot);

    const steerPivot = new THREE.Group();
    hubPivot.add(steerPivot);

    const spinGroup = new THREE.Group();
    steerPivot.add(spinGroup);

    // Tire cylinder + chunky outer tread lugs + 5-spoke rim
    const tireMat = this._trackMat(new THREE.MeshStandardMaterial({ color: '#171a1f', roughness: 0.88 }));
    const tireGeo = this._trackGeo(new THREE.CylinderGeometry(r, r, tireWidth, 24));
    tireGeo.rotateZ(Math.PI * 0.5);
    const tire = new THREE.Mesh(tireGeo, tireMat);
    tire.castShadow = true;
    tire.receiveShadow = true;
    spinGroup.add(tire);

    const rimGeo = this._trackGeo(new THREE.CylinderGeometry(r * 0.56, r * 0.56, tireWidth + 0.02, 16));
    rimGeo.rotateZ(Math.PI * 0.5);
    const rim = new THREE.Mesh(rimGeo, chromeMat);
    spinGroup.add(rim);

    // Visible spokes & tire lugs so rolling rotation is unmistakable
    const spokeGeo = this._trackGeo(new THREE.BoxGeometry(tireWidth + 0.035, r * 0.96, 0.065));
    const sp1 = new THREE.Mesh(spokeGeo, accentMat);
    const sp2 = sp1.clone();
    sp2.rotation.x = Math.PI * 0.33;
    const sp3 = sp1.clone();
    sp3.rotation.x = Math.PI * 0.66;
    spinGroup.add(sp1, sp2, sp3);

    const lugGeo = this._trackGeo(new THREE.BoxGeometry(tireWidth * 0.88, 0.055, 0.11));
    for (let k = 0; k < 8; k++) {
      const a = (k / 8) * Math.PI * 2;
      const lug = new THREE.Mesh(lugGeo, tireMat);
      lug.position.set(0, Math.cos(a) * (r + 0.015), Math.sin(a) * (r + 0.015));
      lug.rotation.x = a;
      spinGroup.add(lug);
    }

    this.wheels.push({
      isFront,
      sign,
      mountX,
      mountY,
      mountZ,
      innerX,
      armLen,
      topY: mountY + 0.28,
      armPivot,
      strutPivot,
      springGroup,
      hubPivot,
      steerPivot,
      spinGroup,
    });
  }

  /**
   * Synchronizes chassis pose, independent 4-wheel travel into arches, struts,
   * steering wheel, brake lights, speedometer needle, and driver ragdoll.
   */
  syncFromPhysics(state, dt = 0.016) {
    this.root.position.copy(state.pos);
    this.chassisGroup.rotation.order = 'YXZ';
    this.chassisGroup.rotation.set(state.pitch, state.yaw, state.roll);

    // Update wheel travel & visible spring/strut kinematics
    const wheelComp = state.wheelComp;
    this.wheelSpinAngle += (state.forwardSpeed / Math.max(0.3, this.spec.wheelRadius)) * dt;

    for (let i = 0; i < 4; i++) {
      const w = this.wheels[i];
      const comp = wheelComp[i] || 0; // 0 = full droop, >0 = compressed upward into wheel arch
      const hubY = w.mountY - this.spec.restLength + comp;
      w.hubPivot.position.y = hubY;

      // A-arm angle between inner chassis hinge and vertical hub travel
      const dy = hubY - (w.mountY - 0.08);
      w.armPivot.rotation.z = Math.atan2(dy, w.armLen) * w.sign;

      // Strut tilts smoothly toward hub & coil spring scales inversely with compression
      const strutDx = w.mountX - w.innerX;
      const strutDy = hubY - w.topY;
      const strutLen = Math.max(0.2, Math.hypot(strutDx, strutDy));
      w.strutPivot.rotation.z = Math.atan2(strutDx, -strutDy);
      w.springGroup.scale.y = THREE.MathUtils.clamp(strutLen / 0.56, 0.36, 1.32);

      // Front wheels steer cleanly
      if (w.isFront) w.steerPivot.rotation.y = state.steerAngle;
      w.spinGroup.rotation.x = this.wheelSpinAngle;
    }

    // Rotate 3D steering wheel inside cabin
    this.steeringWheel.rotation.z = -state.steerAngle * 2.1;

    // Analog speedometer needle sweeps with forward speed
    const spdNorm = Math.min(1.0, Math.abs(state.forwardSpeed) / Math.max(10, this.spec.topSpeed));
    this.speedNeedlePivot.rotation.z = 1.9 - spdNorm * 3.8;

    // Brighten brake lights when braking
    if (this.brakeMat) {
      this.brakeMat.emissiveIntensity = state.isBraking ? 2.8 : 0.45;
    }

    // Update exposed driver G-force & ragdoll physics
    this.chassisGroup.updateMatrixWorld(false);
    this.driver.updateDynamics(
      dt,
      state.accelFwd,
      state.accelLat,
      state.accelVert,
      state.steerAngle,
      this.chassisGroup.quaternion
    );
  }

  dispose() {
    this.driver.dispose();
    for (const g of this._geos) g.dispose();
    for (const m of this._mats) m.dispose();
    for (const t of this._texs) t.dispose();
  }
}
