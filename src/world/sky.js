// Смена дня и ночи: небо, солнце, луна, звёзды, освещение и туман
import * as THREE from 'three';
import { clamp, lerp, smoothstep } from '../core/noise.js';

export const SUNRISE = 5.5, SUNSET = 20.0;
export const NIGHT_START = 20.3, NIGHT_END = 5.6; // когда лезут зомби

const skyVert = `varying vec3 vDir; void main(){ vDir = normalize(position); vec4 p = modelViewMatrix*vec4(position,1.0); gl_Position = projectionMatrix*p; gl_Position.z = gl_Position.w; }`;
const skyFrag = `
uniform vec3 top; uniform vec3 horizon; uniform vec3 sunDir; uniform vec3 sunCol; uniform float stars; uniform float time;
varying vec3 vDir;
float hash(vec3 p){ p = fract(p*0.3183099+.1); p*=17.0; return fract(p.x*p.y*p.z*(p.x+p.y+p.z)); }
void main(){
  vec3 d = normalize(vDir);
  float h = clamp(d.y, -0.2, 1.0);
  vec3 col = mix(horizon, top, pow(clamp(h,0.0,1.0), 0.55));
  if (d.y < 0.0) col = mix(horizon, horizon*0.6, clamp(-d.y*4.0,0.0,1.0));
  float sd = max(dot(d, sunDir), 0.0);
  col += sunCol * (smoothstep(0.9994, 0.9997, sd) * 3.0 + pow(sd, 10.0) * 0.25 + pow(sd, 200.0) * 0.4);
  vec3 moonDir = -sunDir;
  float md = max(dot(d, moonDir), 0.0);
  col += vec3(0.85,0.9,1.0) * (smoothstep(0.9993, 0.9996, md) * 1.2 + pow(md, 60.0) * 0.08) * stars;
  if (stars > 0.0 && d.y > 0.0) {
    vec3 g = floor(d * 260.0);
    float s = hash(g);
    float tw = 0.6 + 0.4*sin(time*2.0 + s*50.0);
    col += vec3(step(0.9975, s) * stars * tw * smoothstep(0.0, 0.25, d.y));
  }
  gl_FragColor = vec4(col, 1.0);
}`;

export class Sky {
  constructor(scene) {
    this.scene = scene;
    this.uniforms = {
      top: { value: new THREE.Color() }, horizon: { value: new THREE.Color() }, sunDir: { value: new THREE.Vector3(0, 1, 0) },
      sunCol: { value: new THREE.Color(1, 0.9, 0.7) }, stars: { value: 0 }, time: { value: 0 },
    };
    const sky = new THREE.Mesh(new THREE.SphereGeometry(3000, 32, 16), new THREE.ShaderMaterial({
      vertexShader: skyVert, fragmentShader: skyFrag, uniforms: this.uniforms, side: THREE.BackSide, depthWrite: false, fog: false,
    }));
    sky.renderOrder = -1;
    sky.frustumCulled = false;
    this.mesh = sky; scene.add(sky);

    this.sun = new THREE.DirectionalLight(0xffffff, 2);
    this.sun.castShadow = true;
    this.sun.shadow.mapSize.set(2048, 2048);
    const sc = this.sun.shadow.camera; sc.left = -70; sc.right = 70; sc.top = 70; sc.bottom = -70; sc.near = 1; sc.far = 400;
    this.sun.shadow.bias = -0.0008; this.sun.shadow.normalBias = 0.04;
    scene.add(this.sun); scene.add(this.sun.target);
    this.hemi = new THREE.HemisphereLight(0xbfdfff, 0x4a5a3a, 0.8);
    scene.add(this.hemi);
    scene.fog = new THREE.Fog(0xaaccee, 60, 520);
    this.sunDir = new THREE.Vector3();
    this.daylight = 1;
  }

  update(hour, center, elapsed) {
    // направление солнца
    let a;
    if (hour >= SUNRISE && hour <= SUNSET) a = (hour - SUNRISE) / (SUNSET - SUNRISE) * Math.PI;
    else { const nh = hour > SUNSET ? hour - SUNSET : hour + 24 - SUNSET; a = Math.PI + nh / (24 - SUNSET + SUNRISE) * Math.PI; }
    const elev = Math.sin(a);
    this.sunDir.set(Math.cos(a), elev, 0.35).normalize();
    this.uniforms.sunDir.value.copy(this.sunDir);
    this.uniforms.time.value = elapsed;

    const day = smoothstep(-0.08, 0.25, elev);      // 0 ночь .. 1 день
    const dusk = clamp(1 - Math.abs(elev) / 0.3, 0, 1) * (1 - smoothstep(0.2, 0.45, elev)); // закат/рассвет
    this.daylight = day;
    const top = new THREE.Color(0x05080f).lerp(new THREE.Color(0x3a7bd5), day);
    const hor = new THREE.Color(0x0b1220).lerp(new THREE.Color(0xb9dcf2), day).lerp(new THREE.Color(0xf08a4b), dusk * 0.75);
    this.uniforms.top.value.copy(top);
    this.uniforms.horizon.value.copy(hor);
    this.uniforms.sunCol.value.setRGB(1, lerp(0.5, 0.92, day), lerp(0.25, 0.75, day));
    this.uniforms.stars.value = 1 - smoothstep(-0.15, 0.1, elev);
    this.scene.fog.color.copy(hor);
    this.scene.fog.far = lerp(170, 560, day);
    this.scene.fog.near = lerp(15, 70, day);

    // свет: днём солнце, ночью луна (свет из противоположной точки)
    const lightDir = elev > -0.05 ? this.sunDir.clone() : this.sunDir.clone().negate();
    if (lightDir.y < 0.15) lightDir.y = 0.15;
    lightDir.normalize();
    this.sun.position.copy(center).addScaledVector(lightDir, 200);
    this.sun.target.position.copy(center);
    this.sun.intensity = elev > -0.05 ? lerp(0.15, 2.0, smoothstep(-0.05, 0.3, elev)) : 0.35;
    this.sun.color.setRGB(1, lerp(0.6, 0.95, day), lerp(0.45, 0.85, day));
    if (elev <= -0.05) this.sun.color.setRGB(0.55, 0.65, 0.95);
    this.hemi.intensity = lerp(0.42, 1.0, day);
    this.hemi.color.setRGB(lerp(0.35, 0.75, day), lerp(0.42, 0.87, day), lerp(0.7, 1.0, day));
    this.hemi.groundColor.setRGB(lerp(0.08, 0.3, day), lerp(0.1, 0.33, day), lerp(0.14, 0.22, day));
  }
}
