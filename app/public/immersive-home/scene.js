const VERTEX = `
attribute vec3 aPosition;
attribute vec3 aNormal;
uniform mat4 uProjectionView;
uniform mat4 uModel;
varying vec3 vNormal;
varying vec3 vPosition;
void main() {
  vec4 world = uModel * vec4(aPosition, 1.0);
  vNormal = mat3(uModel) * aNormal;
  vPosition = world.xyz;
  gl_Position = uProjectionView * world;
}
`;

const FRAGMENT = `
precision mediump float;
uniform vec4 uTint;
uniform float uLit;
uniform float uGlow;
uniform vec3 uEye;
varying vec3 vNormal;
varying vec3 vPosition;
void main() {
  if (uLit < .5) {
    gl_FragColor = uTint;
    return;
  }
  vec3 normal = normalize(vNormal);
  vec3 lightDirection = normalize(vec3(0.50, 1.0, 0.75));
  float diffuse = max(dot(normal, lightDirection), 0.0);
  float rim = pow(1.0 - max(dot(normal, normalize(uEye - vPosition)), 0.0), 3.0);
  vec3 color = uTint.rgb * (.54 + .49 * diffuse);
  color += vec3(.12, .25, .48) * (rim * .36 + uGlow * .52);
  gl_FragColor = vec4(color, uTint.a);
}
`;

const faces = [
  [[0, 0, 1], [[-.5,-.5,.5],[.5,-.5,.5],[.5,.5,.5],[-.5,.5,.5]]],
  [[0, 0,-1], [[.5,-.5,-.5],[-.5,-.5,-.5],[-.5,.5,-.5],[.5,.5,-.5]]],
  [[1, 0, 0], [[.5,-.5,.5],[.5,-.5,-.5],[.5,.5,-.5],[.5,.5,.5]]],
  [[-1,0, 0], [[-.5,-.5,-.5],[-.5,-.5,.5],[-.5,.5,.5],[-.5,.5,-.5]]],
  [[0, 1, 0], [[-.5,.5,.5],[.5,.5,.5],[.5,.5,-.5],[-.5,.5,-.5]]],
  [[0,-1, 0], [[-.5,-.5,-.5],[.5,-.5,-.5],[.5,-.5,.5],[-.5,-.5,.5]]],
];
const boxVertices = faces.flatMap(([normal, points]) =>
  [0, 1, 2, 0, 2, 3].flatMap(index => [...points[index], ...normal]));

function linesFromPairs(pairs) {
  return pairs.flatMap(pair => pair.flatMap(position => [...position, 0, 0, 0]));
}

function boxEdges() {
  const pairs = [];
  for (const a of [-.5, .5]) {
    for (const b of [-.5, .5]) {
      pairs.push([[a,b,-.5], [a,b,.5]], [[a,-.5,b], [a,.5,b]], [[-.5,a,b], [.5,a,b]]);
    }
  }
  return linesFromPairs(pairs);
}

function floorVertices() {
  const pairs = [];
  for (let i = -5; i <= 5; i += 1) {
    const x = i * .68;
    pairs.push([[x,0,-3.4],[x,0,3.4]], [[-3.4,0,x],[3.4,0,x]]);
  }
  return linesFromPairs(pairs);
}

function boardVertices() {
  const pairs = [];
  for (const x of [-1.55, -1.06, 1.06, 1.55]) {
    pairs.push([[x,0,-1.03],[x,0,.9]]);
  }
  for (const z of [-1.03, -.74, .72, .9]) {
    pairs.push([[-1.55,0,z],[1.55,0,z]]);
  }
  return linesFromPairs(pairs);
}

function multiply(a, b) {
  const result = new Float32Array(16);
  for (let column = 0; column < 4; column += 1) {
    for (let row = 0; row < 4; row += 1) {
      result[column * 4 + row] =
        a[row] * b[column * 4] + a[4 + row] * b[column * 4 + 1] +
        a[8 + row] * b[column * 4 + 2] + a[12 + row] * b[column * 4 + 3];
    }
  }
  return result;
}

function perspective(aspect) {
  const f = 1 / Math.tan(.63 / 2);
  const far = 40, near = .1;
  return new Float32Array([
    f / aspect,0,0,0, 0,f,0,0,
    0,0,(far + near) / (near - far),-1, 0,0,2 * far * near / (near - far),0,
  ]);
}

const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const normalized = a => {
  const length = Math.hypot(...a);
  return a.map(value => value / length);
};

function lookAt(eye, target) {
  const back = normalized(eye.map((axis, index) => axis - target[index]));
  const right = normalized(cross([0, 1, 0], back));
  const up = cross(back, right);
  return new Float32Array([
    right[0],up[0],back[0],0,
    right[1],up[1],back[1],0,
    right[2],up[2],back[2],0,
    -dot(right,eye),-dot(up,eye),-dot(back,eye),1,
  ]);
}

function model([x, y, z], [sx, sy, sz], angle) {
  const c = Math.cos(angle), s = Math.sin(angle);
  return new Float32Array([
    c * sx,0,-s * sx,0, 0,sy,0,0, s * sz,0,c * sz,0, x,y,z,1,
  ]);
}

function setupGL(canvas) {
  const gl = canvas.getContext('webgl', {
    alpha: true,
    antialias: true,
    premultipliedAlpha: true,
    powerPreference: 'low-power',
  });
  if (!gl) return null;
  const program = gl.createProgram();
  for (const [type, source] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, FRAGMENT]]) {
    const shader = gl.createShader(type);
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) {
      throw new Error(gl.getShaderInfoLog(shader));
    }
    gl.attachShader(program, shader);
  }
  gl.linkProgram(program);
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) {
    throw new Error(gl.getProgramInfoLog(program));
  }
  gl.useProgram(program);
  gl.enable(gl.DEPTH_TEST);
  gl.depthFunc(gl.LEQUAL);
  gl.enable(gl.BLEND);
  gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
  gl.clearColor(0, 0, 0, 0);

  const locations = Object.fromEntries(['uProjectionView','uModel','uTint','uLit','uGlow','uEye']
    .map(name => [name, gl.getUniformLocation(program, name)]));
  const position = gl.getAttribLocation(program, 'aPosition');
  const normal = gl.getAttribLocation(program, 'aNormal');
  gl.enableVertexAttribArray(position);
  gl.enableVertexAttribArray(normal);
  const geometry = (vertices, mode) => {
    const buffer = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(vertices), gl.STATIC_DRAW);
    return { buffer, mode, count: vertices.length / 6 };
  };
  const box = geometry(boxVertices, gl.TRIANGLES);
  const edges = geometry(boxEdges(), gl.LINES);
  const floor = geometry(floorVertices(), gl.LINES);
  const board = geometry(boardVertices(), gl.LINES);

  function draw(mesh, matrix, color, lit = false, glow = 0) {
    gl.bindBuffer(gl.ARRAY_BUFFER, mesh.buffer);
    gl.vertexAttribPointer(position, 3, gl.FLOAT, false, 24, 0);
    gl.vertexAttribPointer(normal, 3, gl.FLOAT, false, 24, 12);
    gl.uniformMatrix4fv(locations.uModel, false, matrix);
    gl.uniform4fv(locations.uTint, color);
    gl.uniform1f(locations.uLit, lit ? 1 : 0);
    gl.uniform1f(locations.uGlow, glow);
    gl.drawArrays(mesh.mode, 0, mesh.count);
  }

  function frame(aspect, yaw, pitch, highlight) {
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    const angle = .66 + yaw;
    const eye = [Math.sin(angle) * 9.4, 5.85 + pitch, Math.cos(angle) * 9.4];
    gl.uniformMatrix4fv(locations.uProjectionView, false,
      multiply(perspective(aspect), lookAt(eye, [0, .16, 0])));
    gl.uniform3fv(locations.uEye, eye);

    draw(floor, model([0,-1.55,0],[1,1,1],0), [.26,.51,.91,.30]);

    const levels = [
      { y: -1.20, body: [.12,.24,.52], edge: [.46,.67,1], angle: -.09 },
      { y: -.09, body: [.10,.33,.55], edge: [.37,.76,.97], angle: .02 },
      { y: 1.01, body: [.13,.34,.72], edge: [.47,.74,1], angle: .13 },
    ];
    for (const [index, layer] of levels.entries()) {
      const strength = highlight[index];
      const height = layer.y + strength * .12;
      const turn = layer.angle - strength * .07;
      const c = Math.cos(turn), s = Math.sin(turn);
      const local = (x, y, z) => [x * c + z * s, height + y, z * c - x * s];
      const bright = [...layer.edge, .50 + strength * .47];
      const face = [...layer.body, .85 + strength * .13];

      draw(box, model([0,height-.16,0],[3.82,.12,2.48],turn), [.06,.14,.32,.92], true, strength);
      const platform = model([0,height,0],[4.15,.23,2.75],turn);
      draw(box, platform, face, true, strength);
      draw(edges, platform, bright);
      draw(board, model([0,height+.127,0],[1,1,1],turn), [...layer.edge,.24 + strength * .26]);

      if (index === 2) {
        for (const [i, bar] of [.28,.52,.76].entries()) {
          const piece = model(local((i-1) * .68,.13+bar*.5,-.02), [.42,bar,.49], turn);
          draw(box, piece, [.27 + i*.055,.57 + i*.07,.93,1], true, strength*.8);
          draw(edges, piece, [.70,.86,1,.72]);
        }
      } else {
        for (const x of [-.88, 0, .88]) {
          const piece = model(local(x,.186,.02), [.68,.135,.59], turn);
          draw(box, piece, [...layer.edge,.88], true, strength*.8);
          draw(edges, piece, [...layer.edge,.72]);
        }
      }
      for (const x of [-1.78, 1.78]) {
        const marker = model(local(x, .142, 1.06), [.17,.054,.12], turn);
        draw(box, marker, [...layer.edge,1], true, strength);
      }
    }
  }

  return { gl, frame };
}

export function mountScene(root, canvas) {
  let renderer;
  try {
    renderer = setupGL(canvas);
  } catch {
    return { select() {} };
  }
  if (!renderer) return { select() {} };

  const { gl, frame } = renderer;
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const target = [0, 0, 1];
  const highlight = [...target];
  const aim = { x: 0, y: 0 };
  const position = { x: 0, y: 0 };
  let visible = true;
  let lost = false;
  let timer = 0;
  let last = 0;
  let started = null;

  function render(now) {
    timer = 0;
    if (!visible || document.hidden || lost) return;
    if (started === null) started = now;
    const delta = last ? Math.min(50, now - last) : 16;
    last = now;
    const ease = reduced.matches ? 1 : 1 - Math.exp(-delta / 118);
    const settle = (value, goal) => Math.abs(value - goal) < .001 ? goal : value + (goal - value) * ease;
    position.x = settle(position.x, aim.x);
    position.y = settle(position.y, aim.y);
    for (let index = 0; index < highlight.length; index += 1) {
      highlight[index] = settle(highlight[index], target[index]);
    }
    const width = root.clientWidth, height = root.clientHeight;
    if (!width || !height) return;
    const ratio = Math.min(devicePixelRatio || 1, width < 420 ? 1.4 : 1.65);
    const pixelWidth = Math.round(width * ratio), pixelHeight = Math.round(height * ratio);
    if (canvas.width !== pixelWidth || canvas.height !== pixelHeight) {
      canvas.width = pixelWidth;
      canvas.height = pixelHeight;
      gl.viewport(0, 0, pixelWidth, pixelHeight);
    }
    const settleIntro = reduced.matches ? 0 : Math.max(0, 1 - (now - started) / 1550);
    frame(width / height, position.x + settleIntro * -.20, position.y, highlight);
    if (root.dataset.renderer !== 'webgl') root.dataset.renderer = 'webgl';
    if (settleIntro > 0 || position.x !== aim.x || position.y !== aim.y ||
        highlight.some((value,index) => value !== target[index])) requestDraw();
  }

  function requestDraw() {
    if (timer || !visible || document.hidden || lost) return;
    timer = requestAnimationFrame(render);
  }

  function resetAim() {
    aim.x = 0;
    aim.y = 0;
    requestDraw();
  }

  root.addEventListener('pointermove', event => {
    if (reduced.matches || event.pointerType === 'touch') return;
    const bounds = root.getBoundingClientRect();
    aim.x = ((event.clientX - bounds.left) / bounds.width - .5) * .54;
    aim.y = ((event.clientY - bounds.top) / bounds.height - .5) * .66;
    requestDraw();
  }, { passive: true });
  root.addEventListener('pointerleave', resetAim);
  new ResizeObserver(requestDraw).observe(root);
  new IntersectionObserver(([entry]) => {
    visible = entry.isIntersecting;
    if (visible) requestDraw();
  }).observe(root);
  document.addEventListener('visibilitychange', requestDraw);
  reduced.addEventListener('change', resetAim);
  canvas.addEventListener('webglcontextlost', event => {
    event.preventDefault();
    lost = true;
    delete root.dataset.renderer;
  });
  requestDraw();

  return {
    select(index) {
      target.fill(0);
      target[index] = 1;
      requestDraw();
    },
  };
}
