import {
  CAMERA_MODES,
  MAX_UPGRADE_LEVEL,
  SHOP_FREE_AD_COINS,
  SHOP_NO_ADS_PRICE,
  SHOP_PACKS,
  UPGRADE_KEYS,
  UPGRADE_META,
  VEHICLE_ORDER,
  VEHICLES,
  getEffectiveStats,
  getUpgradeCost,
} from '../config/catalog.js';
import { saveManager } from '../core/saveManager.js';
import { backendService } from '../core/backendService.js';
import { webAudio } from '../audio/webAudioEngine.js';

function esc(str) {
  return String(str)
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
}

function fmtNum(n) {
  return Math.round(n).toLocaleString('en-US');
}

/**
 * Renders interactive HUD, multi-touch controls (with independent pointerId tracking),
 * Garage Menu, Pause, Neck-Snap Crash Modal, Shop, Leaderboard, and Settings.
 */
export class HudUi {
  constructor(rootEl, shellEl, vignetteEl, callbacks) {
    this.root = rootEl;
    this.shell = shellEl;
    this.vignette = vignetteEl;
    this.cb = callbacks;

    this.input = {
      gas: false,
      brake: false,
      steerLeft: false,
      steerRight: false,
      horn: false,
    };

    this._keyState = {
      gas: false,
      brake: false,
      steerLeft: false,
      steerRight: false,
      horn: false,
    };
    this._touchPointers = new Map(); // pointerId -> action name
    this._hudEls = null;
    this._toastTimer = 0;
    this._displayFuelRatio = 1.0;

    this._bindGlobalInput();
  }

  _bindGlobalInput() {
    window.addEventListener('keydown', (e) => {
      if (e.target && (e.target.tagName === 'INPUT' || e.target.tagName === 'TEXTAREA')) return;
      const code = e.code;
      if (code === 'ArrowUp' || code === 'KeyW' || code === 'Space') {
        this._keyState.gas = true;
        this._syncInput();
      } else if (code === 'ArrowDown' || code === 'KeyS') {
        this._keyState.brake = true;
        this._syncInput();
      } else if (code === 'ArrowLeft' || code === 'KeyA') {
        this._keyState.steerLeft = true;
        this._syncInput();
      } else if (code === 'ArrowRight' || code === 'KeyD') {
        this._keyState.steerRight = true;
        this._syncInput();
      } else if (code === 'KeyH') {
        webAudio.unlock();
        if (!this._keyState.horn) {
          this._keyState.horn = true;
          this._syncInput();
        }
      } else if (code === 'KeyC' && !e.repeat) {
        if (this.cb.onCycleCamera) this.cb.onCycleCamera();
      } else if ((code === 'Escape' || code === 'KeyP') && !e.repeat) {
        if (this.cb.onTogglePause) this.cb.onTogglePause();
      } else if (code === 'KeyR' && !e.repeat) {
        if (this.cb.onQuickRestart) this.cb.onQuickRestart();
      }
    });

    window.addEventListener('keyup', (e) => {
      const code = e.code;
      if (code === 'ArrowUp' || code === 'KeyW' || code === 'Space') {
        this._keyState.gas = false;
        this._syncInput();
      } else if (code === 'ArrowDown' || code === 'KeyS') {
        this._keyState.brake = false;
        this._syncInput();
      } else if (code === 'ArrowLeft' || code === 'KeyA') {
        this._keyState.steerLeft = false;
        this._syncInput();
      } else if (code === 'ArrowRight' || code === 'KeyD') {
        this._keyState.steerRight = false;
        this._syncInput();
      } else if (code === 'KeyH') {
        this._keyState.horn = false;
        this._syncInput();
      }
    });

    window.addEventListener('blur', () => {
      this._keyState.gas = false;
      this._keyState.brake = false;
      this._keyState.steerLeft = false;
      this._keyState.steerRight = false;
      this._keyState.horn = false;
      this._touchPointers.clear();
      this._syncInput();
    });
  }

  _syncInput() {
    const activeTouch = { gas: false, brake: false, steerLeft: false, steerRight: false, horn: false };
    for (const action of this._touchPointers.values()) {
      activeTouch[action] = true;
    }
    const prevHorn = this.input.horn;
    this.input.gas = this._keyState.gas || activeTouch.gas;
    this.input.brake = this._keyState.brake || activeTouch.brake;
    this.input.steerLeft = this._keyState.steerLeft || activeTouch.steerLeft;
    this.input.steerRight = this._keyState.steerRight || activeTouch.steerRight;
    this.input.horn = this._keyState.horn || activeTouch.horn;

    if (this.input.horn && !prevHorn) {
      webAudio.startHorn();
    } else if (!this.input.horn && prevHorn) {
      webAudio.stopHorn();
    }

    if (this._hudEls) {
      this._hudEls.btnGas?.classList.toggle('active', this.input.gas);
      this._hudEls.btnBrake?.classList.toggle('active', this.input.brake);
      this._hudEls.btnLeft?.classList.toggle('active', this.input.steerLeft);
      this._hudEls.btnRight?.classList.toggle('active', this.input.steerRight);
      this._hudEls.btnHorn?.classList.toggle('active', this.input.horn);
    }
  }

  clearInputs() {
    this._keyState.gas = false;
    this._keyState.brake = false;
    this._keyState.steerLeft = false;
    this._keyState.steerRight = false;
    this._keyState.horn = false;
    this._touchPointers.clear();
    this._syncInput();
  }

  setCrashEffects(active) {
    this.vignette?.classList.toggle('active', Boolean(active));
    this.shell?.classList.toggle('crashed-desat', Boolean(active));
  }

  renderMenu(previewVehicleId) {
    this._hudEls = null;
    this.setCrashEffects(false);
    const data = saveManager.data;
    const vid = previewVehicleId || data.selected_vehicle;
    const spec = VEHICLES[vid] || VEHICLES.buggy;
    const unlocked = data.unlocked_vehicles.includes(vid);
    const eff = getEffectiveStats(vid, data.upgrades[vid] || {});
    const vUpgrades = data.upgrades[vid] || {};

    const speedPct = Math.min(100, Math.round((eff.topSpeed / 64) * 100));
    const torquePct = Math.min(100, Math.round((eff.torque / 48) * 100));
    const suspPct = Math.min(100, Math.round(((eff.springStiffness - 450) / 360) * 100));

    const onlineText = backendService.isOnline()
      ? '<span style="color:#66bb6a;">● ONLAYN</span>'
      : '<span style="color:#ffca28;">● QURILMADA</span>';

    const upgradeCards = UPGRADE_KEYS.map((key) => {
      const meta = UPGRADE_META[key];
      const lvl = vUpgrades[key] || 1;
      const isMax = lvl >= MAX_UPGRADE_LEVEL;
      const cost = getUpgradeCost(lvl);
      const canBuy = unlocked && !isMax && data.coins >= cost;
      return `
        <button class="btn btn-slate interactive" data-upgrade="${key}" ${canBuy ? '' : 'disabled'}
          style="flex-direction:column;gap:4px;padding:8px 6px;border-color:${meta.color}88;">
          <span style="font-size:12px;color:${meta.color};">${meta.title}</span>
          <span style="font-size:13px;">DARAJA ${lvl}/${MAX_UPGRADE_LEVEL}</span>
          <span style="font-size:12px;color:#ffd54f;">${isMax ? 'MAKS' : '🪙 ' + fmtNum(cost)}</span>
        </button>
      `;
    }).join('');

    this.root.innerHTML = `
      <div class="menu-shell">
        <div class="top-row">
          <div class="panel hud-pill interactive" style="min-width:210px;">
            <div style="display:flex;align-items:center;gap:10px;justify-content:space-between;">
              <strong style="font-size:20px;letter-spacing:0.5px;color:#ffd54f;">TINY RIDE 3D</strong>
              <span style="font-size:11px;font-weight:700;">${onlineText}</span>
            </div>
            <div style="font-size:13px;color:#b0bec5;">
              Haydovchi: <strong style="color:#fff;">${esc(data.player_name)}</strong> · Eng yaxshi: <strong style="color:#4fc3f7;">${fmtNum(data.best_distance)}m</strong>
            </div>
          </div>

          <div style="display:flex;gap:8px;flex-wrap:wrap;align-items:center;">
            <div class="panel hud-pill" style="padding:10px 16px;flex-direction:row;align-items:center;gap:8px;">
              <span style="font-size:20px;">🪙</span>
              <strong style="font-size:19px;color:#ffd54f;">${fmtNum(data.coins)}</strong>
            </div>
            <button id="btn-shop" class="btn btn-gold interactive">DOʻKON</button>
            <button id="btn-board" class="btn btn-blue interactive">🏆 ENG YAXSHI</button>
            <button id="btn-settings" class="btn btn-slate interactive">⚙</button>
          </div>
        </div>

        <div class="menu-car-stage">
          <button id="btn-prev-car" class="btn btn-slate interactive" style="font-size:26px;">◀</button>
          <div class="panel menu-side interactive">
            <div style="display:flex;align-items:center;justify-content:space-between;gap:8px;">
              <strong style="font-size:18px;color:${spec.primaryColor};">${esc(spec.name)}</strong>
              <span style="font-size:11px;padding:3px 8px;border-radius:99px;background:#1c2833;color:#90caf9;">OCHIQ KUZOV</span>
            </div>
            <div style="font-size:12px;color:#b0bec5;">${esc(spec.feature)}</div>
            <div style="font-size:11px;color:#cfd8dc;">Eng yuqori tezlik <strong>${Math.round(eff.topSpeed * 3.6)} km/h</strong></div>
            <div class="stat-bar"><div style="width:${speedPct}%;background:#ff7043;"></div></div>
            <div style="font-size:11px;color:#cfd8dc;">Dvigatel kuchi</div>
            <div class="stat-bar"><div style="width:${torquePct}%;background:#ffca28;"></div></div>
            <div style="font-size:11px;color:#cfd8dc;">Amortizator qattiqligi (${Math.round(eff.springStiffness)})</div>
            <div class="stat-bar"><div style="width:${suspPct}%;background:#42a5f5;"></div></div>
            ${
              unlocked
                ? `<div style="margin-top:4px;font-size:12px;color:#66bb6a;font-weight:700;">✓ GARAJ TAYYOR</div>`
                : `<button id="btn-unlock-car" class="btn btn-gold interactive" style="margin-top:6px;" ${data.coins >= spec.cost ? '' : 'disabled'}>OCHISH: 🪙 ${fmtNum(spec.cost)}</button>`
            }
          </div>
          <button id="btn-next-car" class="btn btn-slate interactive" style="font-size:26px;">▶</button>
        </div>

        <div class="panel interactive" style="padding:12px;">
          <div class="upgrade-grid">
            ${upgradeCards}
            <button id="btn-play" class="btn ${unlocked ? 'btn-green' : 'btn-gold'} interactive" style="font-size:20px;padding:10px 26px;">
              ${unlocked ? 'POYGA ▶' : `SOTIB OLISH 🪙 ${fmtNum(spec.cost)}`}
            </button>
          </div>
        </div>
      </div>
    `;

    this.root.querySelector('#btn-prev-car').onclick = () => { webAudio.unlock(); webAudio.playClick(); this.cb.onCycleVehicle(-1); };
    this.root.querySelector('#btn-next-car').onclick = () => { webAudio.unlock(); webAudio.playClick(); this.cb.onCycleVehicle(+1); };
    this.root.querySelector('#btn-shop').onclick = () => { webAudio.unlock(); webAudio.playClick(); this.renderShop(vid); };
    this.root.querySelector('#btn-board').onclick = () => { webAudio.unlock(); webAudio.playClick(); this.renderLeaderboard(vid); };
    this.root.querySelector('#btn-settings').onclick = () => { webAudio.unlock(); webAudio.playClick(); this.renderSettings(vid); };

    const unlockBtn = this.root.querySelector('#btn-unlock-car');
    if (unlockBtn) {
      unlockBtn.onclick = () => {
        webAudio.unlock();
        if (saveManager.unlockVehicle(vid)) {
          webAudio.playCoin();
          this.cb.onSelectVehicle(vid);
        }
      };
    }

    this.root.querySelector('#btn-play').onclick = () => {
      webAudio.unlock();
      webAudio.playClick();
      if (!unlocked) {
        if (saveManager.unlockVehicle(vid)) {
          webAudio.playCoin();
          this.cb.onSelectVehicle(vid);
        }
        return;
      }
      this.cb.onStartRace(vid);
    };

    for (const btn of this.root.querySelectorAll('[data-upgrade]')) {
      btn.onclick = () => {
        webAudio.unlock();
        const key = btn.getAttribute('data-upgrade');
        if (saveManager.upgradeStat(vid, key)) {
          webAudio.playCoin();
          this.cb.onSelectVehicle(vid);
        }
      };
    }
  }

  renderGameHud(camModeIdx = 0) {
    this.clearInputs();
    this._displayFuelRatio = 1.0;
    const camName = CAMERA_MODES[camModeIdx] || CAMERA_MODES[0];

    this.root.innerHTML = `
      <div class="top-row">
        <div class="panel hud-pill">
          <div style="display:flex;gap:14px;align-items:baseline;">
            <strong id="hud-dist" style="font-size:22px;color:#ffd54f;">0 m</strong>
            <span id="hud-speed" style="font-size:15px;font-weight:700;color:#4fc3f7;">0 km/h</span>
            <span id="hud-coins" style="font-size:15px;font-weight:700;color:#fff176;">🪙 0</span>
          </div>
          <div style="display:flex;gap:12px;font-size:12px;color:#b0bec5;">
            <span id="hud-biome">Green Valley</span>
            <span id="hud-score">Ochko: 0</span>
            <span id="hud-flips">Aylanish: 0</span>
          </div>
        </div>

        <div class="panel hud-pill" style="align-items:center;">
          <div style="display:flex;align-items:center;gap:8px;width:100%;justify-content:space-between;">
            <span style="font-size:12px;font-weight:800;color:#cfd8dc;">⛽ YOQILGʻI</span>
            <span id="hud-tunnel-badge" style="font-size:11px;font-weight:900;color:#ffca28;display:none;"></span>
            <span id="hud-nitro" style="font-size:11px;font-weight:900;color:#00e5ff;display:none;">⚡ NITRO!</span>
          </div>
          <div class="fuel-track"><div id="hud-fuel-bar" class="fuel-fill"></div></div>
        </div>

        <div style="display:flex;gap:8px;align-items:center;">
          <button id="btn-cam" class="btn btn-blue interactive" style="padding:8px 12px;font-size:13px;">📷 ${esc(camName)}</button>
          <button id="btn-pause" class="btn btn-slate interactive" style="font-size:18px;">⏸</button>
        </div>
      </div>

      <div class="hud-center-banner">
        <div id="hud-countdown" class="countdown-text" style="display:none;"></div>
        <div id="hud-toast" class="toast-text" style="display:none;"></div>
        <button id="btn-nudge" class="btn btn-gold interactive" style="display:none;">QOTIB QOLDINGIZMI? TURGʻIZISH</button>
      </div>

      <div class="controls-row">
        <div class="steer-cluster">
          <button id="btn-left" class="btn btn-slate steer-btn interactive">◀</button>
          <button id="btn-right" class="btn btn-slate steer-btn interactive">▶</button>
          <button id="btn-horn" class="btn btn-gold horn-btn interactive">📣 SIGNAL<br><span style="font-size:10px;opacity:0.85;">[H]</span></button>
        </div>
        <div class="pedal-cluster">
          <button id="btn-brake" class="btn btn-red pedal-btn interactive">TORMOZ<br><span style="font-size:11px;opacity:0.85;">[S / ▼]</span></button>
          <button id="btn-gas" class="btn btn-green pedal-btn interactive">GAZ<br><span style="font-size:11px;opacity:0.85;">[W / ▲]</span></button>
        </div>
      </div>
    `;

    this._hudEls = {
      dist: this.root.querySelector('#hud-dist'),
      speed: this.root.querySelector('#hud-speed'),
      coins: this.root.querySelector('#hud-coins'),
      biome: this.root.querySelector('#hud-biome'),
      score: this.root.querySelector('#hud-score'),
      flips: this.root.querySelector('#hud-flips'),
      fuelBar: this.root.querySelector('#hud-fuel-bar'),
      tunnelBadge: this.root.querySelector('#hud-tunnel-badge'),
      nitro: this.root.querySelector('#hud-nitro'),
      btnCam: this.root.querySelector('#btn-cam'),
      btnPause: this.root.querySelector('#btn-pause'),
      countdown: this.root.querySelector('#hud-countdown'),
      toast: this.root.querySelector('#hud-toast'),
      btnNudge: this.root.querySelector('#btn-nudge'),
      btnLeft: this.root.querySelector('#btn-left'),
      btnRight: this.root.querySelector('#btn-right'),
      btnHorn: this.root.querySelector('#btn-horn'),
      btnBrake: this.root.querySelector('#btn-brake'),
      btnGas: this.root.querySelector('#btn-gas'),
    };

    const bindTouch = (el, action) => {
      if (!el) return;
      el.addEventListener('pointerdown', (e) => {
        e.preventDefault();
        webAudio.unlock();
        try { el.setPointerCapture(e.pointerId); } catch (_) { /* ignore */ }
        this._touchPointers.set(e.pointerId, action);
        this._syncInput();
      });
      const release = (e) => {
        this._touchPointers.delete(e.pointerId);
        this._syncInput();
      };
      el.addEventListener('pointerup', release);
      el.addEventListener('pointercancel', release);
      el.addEventListener('lostpointercapture', release);
    };

    bindTouch(this._hudEls.btnLeft, 'steerLeft');
    bindTouch(this._hudEls.btnRight, 'steerRight');
    bindTouch(this._hudEls.btnHorn, 'horn');
    bindTouch(this._hudEls.btnBrake, 'brake');
    bindTouch(this._hudEls.btnGas, 'gas');

    this._hudEls.btnCam.onclick = () => {
      webAudio.unlock();
      webAudio.playClick();
      if (this.cb.onCycleCamera) this.cb.onCycleCamera();
    };
    this._hudEls.btnPause.onclick = () => {
      webAudio.unlock();
      webAudio.playClick();
      if (this.cb.onTogglePause) this.cb.onTogglePause();
    };
    this._hudEls.btnNudge.onclick = () => {
      webAudio.unlock();
      if (this.cb.onNudge) this.cb.onNudge();
    };
  }

  setCameraLabel(modeName) {
    if (this._hudEls?.btnCam) {
      this._hudEls.btnCam.textContent = `📷 ${modeName}`;
    }
  }

  setCountdownText(text) {
    if (!this._hudEls?.countdown) return;
    if (!text) {
      this._hudEls.countdown.style.display = 'none';
    } else {
      this._hudEls.countdown.style.display = 'block';
      this._hudEls.countdown.textContent = text;
    }
  }

  showToast(text, color = '#ffd54f', duration = 1.35) {
    if (!this._hudEls?.toast) return;
    this._hudEls.toast.textContent = text;
    this._hudEls.toast.style.color = color;
    this._hudEls.toast.style.display = 'block';
    this._toastTimer = duration;
  }

  updateHud(dt, physics, biome, runCoins, tunnelState = null) {
    if (!this._hudEls) return;
    const h = this._hudEls;
    h.dist.textContent = `${fmtNum(physics.distanceMeters)} m`;
    h.speed.textContent = `${Math.round(Math.abs(physics.forwardSpeed) * 3.6)} km/h`;
    h.coins.textContent = `🪙 ${fmtNum(saveManager.data.coins)} (+${fmtNum(runCoins)})`;
    h.biome.textContent = biome.name;
    h.score.textContent = `Ochko: ${fmtNum(physics.score)}`;
    h.flips.textContent = `Aylanish: ${physics.flips}`;
    if (h.tunnelBadge) {
      if (tunnelState?.inside) {
        h.tunnelBadge.style.display = 'inline';
        h.tunnelBadge.textContent = `🚇 ${Math.round(tunnelState.covered)}/${tunnelState.length}m 🔦`;
      } else if (tunnelState?.headlightsOn) {
        h.tunnelBadge.style.display = 'inline';
        h.tunnelBadge.textContent = '🔦 LIGHTS ON';
      } else {
        h.tunnelBadge.style.display = 'none';
      }
    }

    const fuelRatio = Math.max(0, Math.min(1, physics.fuelSeconds / Math.max(1, physics.maxFuelSeconds)));
    const rate = fuelRatio > this._displayFuelRatio ? 8.5 : 18.0;
    this._displayFuelRatio += (fuelRatio - this._displayFuelRatio) * (1 - Math.exp(-rate * Math.min(dt, 0.05)));
    if (Math.abs(fuelRatio - this._displayFuelRatio) < 0.002) this._displayFuelRatio = fuelRatio;
    h.fuelBar.style.width = `${(this._displayFuelRatio * 100).toFixed(1)}%`;
    h.fuelBar.classList.toggle('low', fuelRatio <= 0.22);
    if (fuelRatio > 0.22) {
      h.fuelBar.style.background = fuelRatio > 0.5 ? '#43a047' : '#ffb300';
    }
    h.nitro.style.display = physics.nitroTimer > 0 ? 'inline' : 'none';
    h.btnNudge.style.display = physics.canNudge ? 'inline-flex' : 'none';

    if (this._toastTimer > 0) {
      this._toastTimer -= dt;
      if (this._toastTimer <= 0) h.toast.style.display = 'none';
    }
  }

  showPauseModal() {
    this.clearInputs();
    this._removeModal();
    const wrap = document.createElement('div');
    wrap.className = 'modal-backdrop interactive';
    wrap.id = 'active-modal';
    wrap.innerHTML = `
      <div class="panel modal-card">
        <h2 style="margin:0;text-align:center;color:#ffd54f;">PAUZA</h2>
        <div style="text-align:center;font-size:13px;color:#b0bec5;"><strong>C</strong> tugmasi — kamerani almashtirish</div>
        <button id="m-resume" class="btn btn-green">▶ DAVOM ETISH</button>
        <button id="m-restart" class="btn btn-gold">↻ TRASSANI QAYTA BOSHLASH</button>
        <button id="m-garage" class="btn btn-slate">🏠 GARAJGA QAYTISH</button>
      </div>
    `;
    this.root.appendChild(wrap);
    wrap.querySelector('#m-resume').onclick = () => { this._removeModal(); this.cb.onTogglePause(); };
    wrap.querySelector('#m-restart').onclick = () => { this._removeModal(); this.cb.onQuickRestart(); };
    wrap.querySelector('#m-garage').onclick = () => { this._removeModal(); this.cb.onReturnMenu(); };
  }

  showGameOverModal(summary) {
    this.clearInputs();
    this._removeModal();
    const wrap = document.createElement('div');
    wrap.className = 'modal-backdrop interactive';
    wrap.id = 'active-modal';
    const isNeck = !/yoqilgʻi/i.test(summary.reason);
    const titleColor = isNeck ? '#ff5252' : '#ffd54f';
    const titleText = isNeck ? 'HAYDOVCHI JAROHAT OLDI' : 'YOQILGʻI TUGADI';
    const canReviveCoins = !summary.revivedOnce && saveManager.data.coins >= 250;

    wrap.innerHTML = `
      <div class="panel modal-card">
        <h2 style="margin:0;text-align:center;color:${titleColor};">${titleText}</h2>
        <div style="text-align:center;font-size:13px;color:#cfd8dc;">${esc(summary.reason)}</div>
        <div class="panel" style="padding:12px;display:grid;grid-template-columns:repeat(2,1fr);gap:10px;text-align:center;">
          <div><div style="font-size:11px;color:#90a4ae;">MASOFA</div><strong style="font-size:20px;color:#4fc3f7;">${fmtNum(summary.distance)} m</strong></div>
          <div><div style="font-size:11px;color:#90a4ae;">OCHKO</div><strong style="font-size:20px;color:#ffd54f;">${fmtNum(summary.score)}</strong></div>
          <div><div style="font-size:11px;color:#90a4ae;">AYLANISHLAR</div><strong style="font-size:18px;">${summary.flips}</strong></div>
          <div><div style="font-size:11px;color:#90a4ae;">YIGʻILGAN TANGALAR</div><strong style="font-size:18px;color:#fff176;">+${fmtNum(summary.runCoins)}</strong></div>
        </div>
        ${summary.isNewRecord ? `<div style="text-align:center;color:#66bb6a;font-weight:900;">🏆 YANGI SHAXSIY REKORD!</div>` : ''}
        ${
          !summary.revivedOnce
            ? `<button id="m-revive" class="btn btn-purple" ${canReviveCoins ? '' : ''}>QAYTA TIRILTIRISH (${saveManager.data.no_ads ? 'BEPUL' : '🪙 250'})</button>`
            : ''
        }
        <button id="m-again" class="btn btn-green">↻ QAYTA BOSHLASH [R]</button>
        <button id="m-garage" class="btn btn-slate">🏠 GARAJ VA YAXSHILASH</button>
      </div>
    `;
    this.root.appendChild(wrap);

    const reviveBtn = wrap.querySelector('#m-revive');
    if (reviveBtn) {
      if (!saveManager.data.no_ads && saveManager.data.coins < 250) reviveBtn.disabled = true;
      reviveBtn.onclick = () => {
        if (saveManager.data.no_ads || saveManager.spendCoins(250)) {
          webAudio.playFuel();
          this._removeModal();
          this.cb.onRevive();
        }
      };
    }
    wrap.querySelector('#m-again').onclick = () => { this._removeModal(); this.cb.onQuickRestart(); };
    wrap.querySelector('#m-garage').onclick = () => { this._removeModal(); this.cb.onReturnMenu(); };
  }

  renderShop(vid) {
    this._removeModal();
    const wrap = document.createElement('div');
    wrap.className = 'modal-backdrop interactive';
    wrap.id = 'active-modal';
    const packsHtml = SHOP_PACKS.map((p, idx) => `
      <button class="btn btn-gold" data-pack="${idx}" style="justify-content:space-between;padding:12px 16px;">
        <span>${esc(p.title)} (+🪙 ${fmtNum(p.coins)})</span>
        <strong>${esc(p.price)}</strong>
      </button>
    `).join('');

    wrap.innerHTML = `
      <div class="panel modal-card">
        <div style="display:flex;justify-content:space-between;align-items:center;">
          <h2 style="margin:0;color:#ffd54f;">TANGALAR DOʻKONI</h2>
          <strong>🪙 ${fmtNum(saveManager.data.coins)}</strong>
        </div>
        <button id="s-free" class="btn btn-purple">📺 BONUS (+🪙 ${SHOP_FREE_AD_COINS})</button>
        ${
          saveManager.data.no_ads
            ? `<div style="text-align:center;color:#66bb6a;font-weight:800;">✓ REKLAMASIZ REJIM YOQILGAN</div>`
            : `<button id="s-noads" class="btn btn-blue">🛡 REKLAMASIZ REJIM (${SHOP_NO_ADS_PRICE})</button>`
        }
        ${packsHtml}
        <button id="s-close" class="btn btn-slate">YOPISH</button>
      </div>
    `;
    this.root.appendChild(wrap);
    wrap.querySelector('#s-free').onclick = () => {
      saveManager.addCoins(SHOP_FREE_AD_COINS);
      webAudio.playCoin();
      backendService.syncProfile();
      this.renderMenu(vid);
      this.renderShop(vid);
    };
    const noAds = wrap.querySelector('#s-noads');
    if (noAds) {
      noAds.onclick = () => {
        saveManager.data.no_ads = true;
        saveManager.save();
        webAudio.playCoin();
        backendService.syncProfile();
        this.renderMenu(vid);
        this.renderShop(vid);
      };
    }
    for (const btn of wrap.querySelectorAll('[data-pack]')) {
      btn.onclick = () => {
        const p = SHOP_PACKS[Number(btn.getAttribute('data-pack'))];
        if (p) {
          saveManager.addCoins(p.coins);
          webAudio.playCoin();
          backendService.syncProfile();
          this.renderMenu(vid);
          this.renderShop(vid);
        }
      };
    }
    wrap.querySelector('#s-close').onclick = () => { this._removeModal(); };
  }

  async renderLeaderboard(vid, selectedTrackId) {
    this._removeModal();
    const activeTrack = selectedTrackId || this.cb.getActiveTrackId?.() || backendService.lastTrackId || 'valley_01';
    const tracks = [
      { id: 'valley_01', label: 'Valley' },
      { id: 'desert_01', label: 'Desert' },
      { id: 'arctic_01', label: 'Arctic' },
    ];
    const wrap = document.createElement('div');
    wrap.className = 'modal-backdrop interactive';
    wrap.id = 'active-modal';
    wrap.innerHTML = `
      <div class="panel modal-card">
        <h2 style="margin:0;color:#4fc3f7;">🏆 REYTING</h2>
        <div style="display:flex;gap:8px;">
          ${tracks.map((t) => `<button data-track="${t.id}" class="btn ${t.id === activeTrack ? 'btn-blue' : 'btn-slate'}" style="flex:1;min-height:48px;font-size:13px;">${t.label}</button>`).join('')}
        </div>
        <div id="lb-body" style="min-height:160px;font-size:14px;color:#cfd8dc;">Natijalar yuklanmoqda…</div>
        <button id="lb-close" class="btn btn-slate">YOPISH</button>
      </div>
    `;
    this.root.appendChild(wrap);
    wrap.querySelector('#lb-close').onclick = () => { this._removeModal(); };
    for (const tb of wrap.querySelectorAll('[data-track]')) {
      tb.onclick = () => {
        webAudio.playClick();
        this.renderLeaderboard(vid, tb.getAttribute('data-track'));
      };
    }

    const rows = await backendService.fetchLeaderboard(activeTrack);
    const body = wrap.querySelector('#lb-body');
    if (!body) return;
    if (!rows || !rows.length) {
      body.innerHTML = `<div style="padding:20px;text-align:center;">${esc(activeTrack)} trassasida hali natija yoʻq — birinchi boʻling!</div>`;
      return;
    }
    const onlineLabel = backendService.isConfigured() && backendService.isOnline()
      ? `Supabase Live Cloud (${esc(activeTrack)})`
      : `Offline Local Fallback (${esc(backendService.lastTrackId)})`;
    body.innerHTML = `
      <div style="font-size:12px;color:${backendService.isOnline() ? '#66bb6a' : '#ffca28'};margin-bottom:8px;">
        Source: ${onlineLabel}
      </div>
      ${rows.slice(0, 10).map((r, i) => `
        <div style="display:flex;justify-content:space-between;padding:7px 10px;border-radius:8px;background:${i % 2 === 0 ? 'rgba(255,255,255,0.05)' : 'transparent'};">
          <span><strong>#${i + 1}</strong> ${esc(r.username || 'Racer')} (${esc(r.vehicle_used || 'buggy')})</span>
          <span style="color:#ffd54f;"><strong>${fmtNum(r.best_distance || 0)}m</strong> · ${fmtNum(r.best_score || 0)} ochko</span>
        </div>
      `).join('')}
    `;
  }

  renderSettings(vid) {
    this._removeModal();
    const wrap = document.createElement('div');
    wrap.className = 'modal-backdrop interactive';
    wrap.id = 'active-modal';
    const d = saveManager.data;
    wrap.innerHTML = `
      <div class="panel modal-card">
        <h2 style="margin:0;color:#cfd8dc;">⚙ SOZLAMALAR</h2>
        <label style="display:flex;flex-direction:column;gap:6px;font-size:13px;">
          Driver Display Name
          <input id="set-name" type="text" maxlength="16" value="${esc(d.player_name)}"
            style="padding:10px 12px;border-radius:10px;border:2px solid #455a64;background:#0e151d;color:#fff;font-size:15px;" />
        </label>
        <div style="display:flex;gap:10px;flex-wrap:wrap;">
          <button id="set-sfx" class="btn ${d.settings.sfx ? 'btn-green' : 'btn-slate'}" style="flex:1;">OVOZLAR: ${d.settings.sfx ? 'YONIQ' : 'OʻCHIQ'}</button>
          <button id="set-music" class="btn ${d.settings.music ? 'btn-green' : 'btn-slate'}" style="flex:1;">MUSIQA: ${d.settings.music ? 'YONIQ' : 'OʻCHIQ'}</button>
          <button id="set-vib" class="btn ${d.settings.vibration ? 'btn-green' : 'btn-slate'}" style="flex:1;">TEBRANISH: ${d.settings.vibration ? 'YONIQ' : 'OʻCHIQ'}</button>
        </div>
        <div style="font-size:12px;color:#90a4ae;">
          Controls: <strong>W/▲</strong> Gaz · <strong>S/▼</strong> Tormoz · <strong>A/D</strong> Rul · <strong>C</strong> Camera Mode
          · <a href="privacy.html" target="_blank" style="color:#4fc3f7;">Maxfiylik siyosati</a>
        </div>
        <button id="set-save" class="btn btn-blue">SAQLASH VA YOPISH</button>
      </div>
    `;
    this.root.appendChild(wrap);
    wrap.querySelector('#set-sfx').onclick = () => {
      d.settings.sfx = !d.settings.sfx;
      if (!d.settings.sfx) webAudio.setEngineActive(false);
      saveManager.save();
      this.renderSettings(vid);
    };
    wrap.querySelector('#set-music').onclick = () => {
      d.settings.music = !d.settings.music;
      saveManager.save();
      webAudio.unlock();
      webAudio.refreshMusic();
      this.renderSettings(vid);
    };
    wrap.querySelector('#set-vib').onclick = () => {
      d.settings.vibration = !d.settings.vibration;
      saveManager.save();
      if (d.settings.vibration && navigator?.vibrate) {
        try { navigator.vibrate([15]); } catch (_) { /* ignore */ }
      }
      this.renderSettings(vid);
    };
    wrap.querySelector('#set-save').onclick = () => {
      const val = wrap.querySelector('#set-name').value.trim();
      if (val) d.player_name = val.slice(0, 16);
      saveManager.save();
      backendService.syncProfile();
      this._removeModal();
      this.renderMenu(vid);
    };
  }

  _removeModal() {
    const old = this.root.querySelector('#active-modal');
    if (old) old.remove();
  }
}
