// Seasonal snow: flakes fall over the page and settle into a bank along the bottom of the viewport. Dragging on
// the bank rolls a snowball that grows while it picks up snow; lifting a ball and dropping it onto a bigger one
// stacks it, and a stack of three becomes a snowman. Pointer input is taken only where snow or a ball lies.
(function () {
  "use strict";

  var COLUMN = 4;
  var MAX_BALLS = 12;
  var GRAVITY = 1800;
  var SINK = 0.9;
  var OVERLAP = 0.82;

  var reduceMotion = matchMedia("(prefers-reduced-motion: reduce)");
  var darkScheme = matchMedia("(prefers-color-scheme: dark)");

  var canvas = document.createElement("canvas");
  canvas.setAttribute("aria-hidden", "true");
  canvas.style.cssText = "position:fixed;inset:0;width:100%;height:100%;pointer-events:none;z-index:50";
  var ctx = canvas.getContext("2d");

  var width = 0;
  var height = 0;
  var scale = 1;
  var bank = new Float32Array(0);
  var caps = new Float32Array(0);
  var maxRadius = 30;
  var flakes = [];
  var balls = [];
  var drag = null;
  var colors = null;
  var bankFill = null;

  var frame = 0;
  var lastTime = 0;
  var clock = 0;

  function pickColors() {
    colors = darkScheme.matches ? {
      flake: "rgba(240, 244, 255, 0.85)", flakeEdge: null,
      bankTop: "#eef2f9", bankBottom: "#c9d3e2", bankEdge: null,
      ballLight: "#ffffff", ballDark: "#bcc7d8", speck: "rgba(120, 138, 168, 0.45)",
      coal: "#202020", carrot: "#f0882a", stick: "#8a5a32"
    } : {
      flake: "#ffffff", flakeEdge: "rgba(105, 120, 150, 0.45)",
      bankTop: "#ffffff", bankBottom: "#e2e8f1", bankEdge: "rgba(120, 136, 165, 0.55)",
      ballLight: "#ffffff", ballDark: "#cdd6e3", speck: "rgba(110, 128, 160, 0.4)",
      coal: "#26231f", carrot: "#e8761a", stick: "#6b4423"
    };
    bankFill = null;
  }

  function bankAt(x) {
    var position = Math.max(0, Math.min(bank.length - 1, x / COLUMN));
    var left = Math.floor(position);
    var right = Math.min(bank.length - 1, left + 1);
    return bank[left] + (bank[right] - bank[left]) * (position - left);
  }

  function groundY(ball) {
    return height - bankAt(ball.x) - ball.r * SINK;
  }

  function newFlake(anywhere) {
    var r = 0.8 + Math.pow(Math.random(), 2) * 2.2;
    return {
      x: Math.random() * width,
      y: anywhere ? Math.random() * height : -r - Math.random() * 60,
      r: r,
      fall: 28 + r * 18 + Math.random() * 14,
      sway: 0.6 + Math.random() * 1.2,
      phase: Math.random() * 6.3
    };
  }

  function resize() {
    var oldBank = bank;
    width = innerWidth;
    height = innerHeight;
    scale = Math.min(window.devicePixelRatio || 1, 1.5);
    canvas.width = Math.round(width * scale);
    canvas.height = Math.round(height * scale);
    maxRadius = Math.max(30, Math.min(64, width * 0.045));

    var deepest = Math.max(20, Math.min(40, height * 0.045));
    var columns = Math.ceil(width / COLUMN) + 1;
    bank = new Float32Array(columns);
    caps = new Float32Array(columns);
    for (var i = 0; i < columns; i++) {
      caps[i] = deepest * (0.8 + 0.12 * Math.sin(i * 0.05) + 0.08 * Math.sin(i * 0.17 + 2));
      bank[i] = oldBank.length
        ? Math.min(caps[i], oldBank[Math.round(i * (oldBank.length - 1) / (columns - 1))])
        : caps[i] * (0.62 + 0.1 * Math.sin(i * 0.09 + 1));
    }

    var wanted = reduceMotion.matches ? 0 : Math.min(260, Math.round(width * height / 5000));
    while (flakes.length < wanted) flakes.push(newFlake(true));
    flakes.length = wanted;

    balls.forEach(function (ball) { ball.x = Math.min(ball.x, width - ball.r); });
    bankFill = null;
    wake();
  }

  function stackSize(ball) {
    while (ball.below) ball = ball.below;
    return chainLength(ball);
  }

  function chainLength(ball) {
    var size = 1;
    while (ball.above) { ball = ball.above; size++; }
    return size;
  }

  function scoop(fromX, toX) {
    var first = Math.max(0, Math.floor(Math.min(fromX, toX) / COLUMN));
    var last = Math.min(bank.length - 1, Math.ceil(Math.max(fromX, toX) / COLUMN));
    for (var i = first; i <= last; i++) bank[i] = Math.max(1, bank[i] - 0.5);
  }

  function roll(ball, toX) {
    var travel = toX - ball.x;
    if (!travel) return;

    if (bankAt(toX) > 3 && ball.r < maxRadius) {
      ball.r = Math.min(maxRadius, Math.sqrt(ball.r * ball.r + Math.abs(travel) * maxRadius * 0.08));
      scoop(ball.x, toX);
    }

    ball.x = toX;
    ball.angle += travel / ball.r;
  }

  function landingTarget(ball) {
    var carried = chainLength(ball);
    for (var i = balls.length - 1; i >= 0; i--) {
      var other = balls[i];
      if (other === ball || other.above || other.falling || (drag && other === drag.ball)) continue;
      if (other.r <= ball.r || stackSize(other) + carried > 3) continue;
      if (Math.abs(other.x - ball.x) > other.r * 0.65) continue;
      if (ball.y >= other.y - (other.r + ball.r) * OVERLAP - 4) return other;
    }
    return null;
  }

  function updateBalls(dt) {
    var held = drag && drag.ball;
    if (held) {
      var x = Math.max(held.r, Math.min(width - held.r, drag.x + drag.dx));
      var y = drag.y + drag.dy;
      if (y >= groundY(held) - 2) {
        roll(held, x);
        held.y = groundY(held);
      } else {
        held.angle += (x - held.x) / held.r;
        held.x = x;
        held.y = y;
      }
    }

    balls.forEach(function (ball) {
      if (!ball.falling) return;
      ball.vy += GRAVITY * dt;
      ball.y += ball.vy * dt;
      var target = landingTarget(ball);
      if (target) {
        ball.falling = false;
        ball.below = target;
        target.above = ball;
      } else if (ball.y >= groundY(ball)) {
        ball.falling = false;
      }
    });

    balls.forEach(function (ball) {
      if (ball.below) return;
      if (ball !== held && !ball.falling) ball.y = groundY(ball);
      for (var below = ball, above = ball.above; above; below = above, above = above.above) {
        above.x = below.x;
        above.y = below.y - (below.r + above.r) * OVERLAP;
      }
    });
  }

  function updateSnow(dt) {
    clock += dt;
    var wind = 14 * Math.sin(clock * 0.13) + 7 * Math.sin(clock * 0.41 + 1);

    for (var i = 0; i < flakes.length; i++) {
      var flake = flakes[i];
      flake.y += flake.fall * dt;
      flake.x += (wind + 10 * Math.sin(clock * flake.sway + flake.phase)) * dt * flake.r * 0.5;
      if (flake.x < -4) flake.x += width + 8;
      else if (flake.x > width + 4) flake.x -= width + 8;

      if (flake.y >= height - bankAt(flake.x)) {
        var column = Math.max(0, Math.min(bank.length - 1, Math.round(flake.x / COLUMN)));
        if (bank[column] < caps[column]) bank[column] += flake.r * flake.r * 0.12;
        flakes[i] = newFlake(false);
      }
    }

    // Snow slides off any slope steeper than about 13 degrees.
    var slope = COLUMN * 0.23;
    for (var c = 0; c < bank.length - 1; c++) {
      var step = bank[c] - bank[c + 1];
      if (Math.abs(step) > slope) {
        var move = (step - Math.sign(step) * slope) / 2;
        bank[c] -= move;
        bank[c + 1] += move;
      }
    }
  }

  function drawFlakes() {
    if (!flakes.length) return;
    ctx.beginPath();
    flakes.forEach(function (flake) {
      ctx.moveTo(flake.x + flake.r, flake.y);
      ctx.arc(flake.x, flake.y, flake.r, 0, 6.2832);
    });
    ctx.fillStyle = colors.flake;
    ctx.fill();
    if (colors.flakeEdge) {
      ctx.lineWidth = 0.6;
      ctx.strokeStyle = colors.flakeEdge;
      ctx.stroke();
    }
  }

  function drawBank() {
    if (!bankFill) {
      bankFill = ctx.createLinearGradient(0, height - 45, 0, height);
      bankFill.addColorStop(0, colors.bankTop);
      bankFill.addColorStop(1, colors.bankBottom);
    }

    ctx.beginPath();
    ctx.moveTo(0, height - bank[0]);
    for (var i = 1; i < bank.length; i++) ctx.lineTo(i * COLUMN, height - bank[i]);
    if (colors.bankEdge) {
      ctx.lineWidth = 1;
      ctx.strokeStyle = colors.bankEdge;
      ctx.stroke();
    }
    ctx.lineTo(width, height);
    ctx.lineTo(0, height);
    ctx.fillStyle = bankFill;
    ctx.fill();
  }

  function drawBall(ball) {
    var shade = ctx.createRadialGradient(ball.x - ball.r * 0.35, ball.y - ball.r * 0.4, ball.r * 0.1, ball.x, ball.y, ball.r);
    shade.addColorStop(0, colors.ballLight);
    shade.addColorStop(1, colors.ballDark);
    ctx.beginPath();
    ctx.arc(ball.x, ball.y, ball.r, 0, 6.2832);
    ctx.fillStyle = shade;
    ctx.fill();

    // Specks on the surface make the rolling visible.
    ctx.beginPath();
    for (var k = 0; k < 5; k++) {
      var angle = ball.angle + k * 1.2566;
      var distance = ball.r * (k % 2 ? 0.45 : 0.68);
      var x = ball.x + Math.cos(angle) * distance;
      var y = ball.y + Math.sin(angle) * distance;
      var size = Math.max(0.8, ball.r * 0.05);
      ctx.moveTo(x + size, y);
      ctx.arc(x, y, size, 0, 6.2832);
    }
    ctx.fillStyle = colors.speck;
    ctx.fill();
  }

  function dot(x, y, r) {
    ctx.moveTo(x + r, y);
    ctx.arc(x, y, r, 0, 6.2832);
  }

  function drawArms(body) {
    ctx.lineCap = "round";
    ctx.lineWidth = Math.max(2, body.r * 0.07);
    ctx.strokeStyle = colors.stick;
    ctx.beginPath();
    [-1, 1].forEach(function (side) {
      var startX = body.x + side * body.r * 0.8;
      var startY = body.y - body.r * 0.15;
      var endX = body.x + side * body.r * 1.95;
      var endY = body.y - body.r * 0.95;
      var forkX = startX + (endX - startX) * 0.7;
      var forkY = startY + (endY - startY) * 0.7;
      ctx.moveTo(startX, startY);
      ctx.lineTo(endX, endY);
      ctx.moveTo(forkX, forkY);
      ctx.lineTo(forkX + side * body.r * 0.12, forkY - body.r * 0.38);
    });
    ctx.stroke();
  }

  function drawFace(head, body) {
    var r = head.r;
    ctx.beginPath();
    dot(head.x - r * 0.32, head.y - r * 0.25, Math.max(1.4, r * 0.09));
    dot(head.x + r * 0.32, head.y - r * 0.25, Math.max(1.4, r * 0.09));
    for (var k = 0; k < 5; k++) {
      var angle = 0.28 * Math.PI + k * 0.11 * Math.PI;
      dot(head.x + Math.cos(angle) * r * 0.52, head.y + Math.sin(angle) * r * 0.48, Math.max(1, r * 0.055));
    }
    for (var b = 0; b < 3; b++) dot(body.x, body.y - body.r * 0.45 + b * body.r * 0.42, Math.max(1.4, body.r * 0.08));
    ctx.fillStyle = colors.coal;
    ctx.fill();

    ctx.beginPath();
    ctx.moveTo(head.x - r * 0.02, head.y - r * 0.12);
    ctx.lineTo(head.x + r * 0.95, head.y + r * 0.02);
    ctx.lineTo(head.x - r * 0.02, head.y + r * 0.1);
    ctx.closePath();
    ctx.fillStyle = colors.carrot;
    ctx.fill();
  }

  function draw() {
    ctx.setTransform(scale, 0, 0, scale, 0, 0);
    ctx.clearRect(0, 0, width, height);
    drawFlakes();
    drawBank();

    balls.forEach(function (ball) {
      if (ball.below) return;
      var middle = ball.above;
      var head = middle && middle.above;
      if (head) drawArms(middle);
      for (var part = ball; part; part = part.above) drawBall(part);
      if (head) drawFace(head, middle);
    });
  }

  function animating() {
    return !document.hidden && (flakes.length > 0 || drag || balls.some(function (ball) { return ball.falling; }));
  }

  function tick(now) {
    frame = 0;
    var dt = Math.min(0.05, Math.max(0, (now - lastTime) / 1000));
    lastTime = now;
    if (!reduceMotion.matches) updateSnow(dt);
    updateBalls(dt);
    draw();
    if (animating()) frame = requestAnimationFrame(tick);
  }

  function wake() {
    if (frame || document.hidden) return;
    lastTime = performance.now();
    frame = requestAnimationFrame(tick);
  }

  // Returns the highest ball under the pointer, so a stack's head is lifted before its body.
  function ballAt(x, y) {
    var hit = null;
    balls.forEach(function (ball) {
      var dx = x - ball.x;
      var dy = y - ball.y;
      if (dx * dx + dy * dy <= (ball.r + 4) * (ball.r + 4) && (!hit || ball.y < hit.y)) hit = ball;
    });
    return hit;
  }

  function onSnow(x, y) {
    var depth = bankAt(x);
    return depth > 3 && y >= height - depth - 6;
  }

  function newBall(x) {
    if (balls.length >= MAX_BALLS) {
      var spare = balls.findIndex(function (ball) { return !ball.below && !ball.above; });
      if (spare < 0) return null;
      balls.splice(spare, 1);
    }
    var ball = { x: x, y: 0, r: 6, angle: 0, vy: 0, falling: false, below: null, above: null };
    ball.y = groundY(ball);
    balls.push(ball);
    return ball;
  }

  function onPointerDown(event) {
    if (drag || event.button !== 0 || !event.isPrimary) return;
    var x = event.clientX;
    var y = event.clientY;
    var ball = ballAt(x, y) || (onSnow(x, y) ? newBall(x) : null);
    if (!ball) return;

    event.preventDefault();
    if (ball.below) {
      ball.below.above = null;
      ball.below = null;
    }
    ball.falling = false;
    ball.vy = 0;

    // Dragging a stack's lower ball carries the balls above it.
    balls.splice(balls.indexOf(ball), 1);
    balls.push(ball);

    drag = { ball: ball, id: event.pointerId, x: x, y: y, dx: ball.x - x, dy: ball.y - y, startX: x, startY: y };
    document.documentElement.style.cursor = "grabbing";
    wake();
  }

  function onPointerMove(event) {
    if (drag) {
      if (event.pointerId !== drag.id) return;
      drag.x = event.clientX;
      drag.y = event.clientY;
      wake();
      return;
    }

    if (event.pointerType === "mouse") {
      var over = ballAt(event.clientX, event.clientY) || onSnow(event.clientX, event.clientY);
      var cursor = over ? "grab" : "";
      if (document.documentElement.style.cursor !== cursor) document.documentElement.style.cursor = cursor;
    }
  }

  function swallowClick(event) {
    event.preventDefault();
    event.stopPropagation();
  }

  function onPointerUp(event) {
    if (!drag || event.pointerId !== drag.id) return;
    if (event.type === "pointerup") {
      drag.x = event.clientX;
      drag.y = event.clientY;
      updateBalls(0);
    }

    var ball = drag.ball;
    if (ball.y < groundY(ball) - 2) {
      ball.falling = true;
      ball.vy = 0;
    }

    if (Math.abs(event.clientX - drag.startX) + Math.abs(event.clientY - drag.startY) > 6) {
      addEventListener("click", swallowClick, true);
      setTimeout(function () { removeEventListener("click", swallowClick, true); }, 0);
    }

    drag = null;
    document.documentElement.style.cursor = "";
    wake();
  }

  function start() {
    pickColors();
    document.body.appendChild(canvas);
    resize();

    addEventListener("resize", resize);
    document.addEventListener("visibilitychange", function () {
      if (document.hidden) {
        cancelAnimationFrame(frame);
        frame = 0;
      } else {
        wake();
      }
    });
    reduceMotion.addEventListener("change", resize);
    darkScheme.addEventListener("change", function () { pickColors(); wake(); });

    document.addEventListener("pointerdown", onPointerDown, { capture: true, passive: false });
    addEventListener("pointermove", onPointerMove, { passive: true });
    addEventListener("pointerup", onPointerUp);
    addEventListener("pointercancel", onPointerUp);

    // Keeps a drag on the snow from scrolling the page or selecting text.
    document.addEventListener("touchstart", function (event) { if (drag) event.preventDefault(); }, { capture: true, passive: false });
    document.addEventListener("selectstart", function (event) { if (drag) event.preventDefault(); }, true);
  }

  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start);
  else start();
})();
