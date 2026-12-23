// Seasonal snow for the landing page. Flakes fall over the page, past its sides, and settle on the top edges of
// its buttons, videos and blocks, which are solid to them, sliding off their ends. Where a mouse or pen drives a
// wide view, the moving pointer pushes the snow aside and ploughs it into a ball; nudging a ball rolls it on, and
// it picks up the snow it rolls over. A smaller ball that comes to rest on a bigger one sticks to it, and three
// make a snowman. Balls are matter.js bodies, loaded after the page. Nothing here takes pointer input from the
// page.
(function () {
  "use strict";

  var LEDGES = ".actions .button, .trailer video, .features video, .install-bar, pre";
  var CELL = 4;
  var DEPTH = 10;
  var REPOSE = 2.5;
  var DEPOSIT = 6;
  var HEADROOM = 30;
  var SEED_RADIUS = 6;
  var MAX_RADIUS = 44;
  var MAX_BALLS = 5;
  var STICK_TICKS = 8;
  var LIFT_STEPS = 15;
  var MERGE_EASE = 0.3;
  var MERGE_TIME = 150;
  var STEP = 1000 / 60;
  var MOUSE_RADIUS = 12;
  var TOUCH_RADIUS = 20;
  // The pointer only nudges snow. --snow-push on :root scales all of it; 0 turns pushing off.
  var PUSH = 1;
  var FLAKE_REACH = 80;
  var FLAKE_PUSH = 2200;
  var FLAKE_SPEED = 200;
  var BALL_REACH = 14;
  var BALL_SPEED = 1.2;
  var SIDE_MARGIN = 40;
  // Share of the view height the simulated air reaches beyond the top and bottom edges.
  var BAND = 0.3;
  var SPAWN_TRIES = 6;
  var MAX_CORNER = 12;
  var BALL = 1;
  var FIRST_LEDGE_BIT = 1;
  var LEDGE_BITS = 24;
  var SLAB = 40;

  var script = document.currentScript;
  var reduceMotion = matchMedia("(prefers-reduced-motion: reduce)");
  // Only a mouse or pen on a wide view pushes snow; phones and tablets just watch it fall, without the physics.
  var interactive = matchMedia("(pointer: fine) and (min-width: 50rem)");
  var scale = Math.min(window.devicePixelRatio || 1, 1.5);

  // Snow lying on the page lives in a layer in document coordinates, so it scrolls, smooth-scrolls and
  // overscrolls with the page itself. Falling flakes are drawn on a fixed canvas but live in document
  // coordinates too, simulated in a band reaching past the view, so the air the page scrolls into is already
  // snowing. Both sit above the page content and below the sticky header and its menus.
  var layer = null;
  var sky = null;
  var skyContext = null;
  var sprite = null;
  var colors = null;

  var viewWidth = 0;
  var viewHeight = 0;
  var band = 0;
  var pageWidth = 0;
  var pageHeight = 0;
  var scrollX = 0;
  var scrollY = 0;
  var push = PUSH;

  var flakes = [];
  var ledges = [];
  var roots = [];
  var merges = [];
  var touching = [];
  var fading = [];

  var Matter = null;
  var engine = null;

  var hand = {
    clientX: 0, clientY: 0,
    x: 0, y: 0, sweptX: 0, sweptY: 0,
    vx: 0, vy: 0,
    inside: false, touch: false, solid: false,
    quietUntil: 0
  };

  var running = false;
  var frameId = 0;
  var lastTime = 0;
  var backlog = 0;
  var tick = 0;
  var nextLedgeBit = 0;
  var observer = null;
  var measureQueued = false;

  // White snow needs a cool shaded rim to show on the light page.
  // The page sets the snow colours through custom properties on :root; these are the defaults for a dark page.
  var PALETTE = {
    flake: ["--snow-flake", "#ffffff"],
    top: ["--snow-top", "#ffffff"],
    bottom: ["--snow-bottom", "#d6e0ee"],
    edge: ["--snow-edge", "rgba(255, 255, 255, 0.6)"],
    ballLight: ["--snow-ball-light", "#eef3fa"],
    ballDark: ["--snow-ball-dark", "#c2cfe1"],
    coal: ["--snow-coal", "#2a2f38"],
    carrot: ["--snow-carrot", "#f08a3c"]
  };

  function pickColors() {
    var style = getComputedStyle(document.documentElement);
    colors = {};
    Object.keys(PALETTE).forEach(function (name) {
      colors[name] = style.getPropertyValue(PALETTE[name][0]).trim() || PALETTE[name][1];
    });
    var strength = parseFloat(style.getPropertyValue("--snow-push"));
    push = isNaN(strength) ? PUSH : Math.max(0, strength);
    colors.ball = "radial-gradient(circle at 38% 30%," + colors.top + " 0," + colors.ballLight + " 45%," + colors.ballDark + " 100%)";
    sprite = makeSprite();
  }

  function makeSprite() {
    var canvas = document.createElement("canvas");
    canvas.width = canvas.height = 32;

    var context = canvas.getContext("2d");
    var glow = context.createRadialGradient(16, 16, 0, 16, 16, 16);
    glow.addColorStop(0, "rgba(0, 0, 0, 1)");
    glow.addColorStop(0.45, "rgba(0, 0, 0, 0.9)");
    glow.addColorStop(1, "rgba(0, 0, 0, 0)");
    context.fillStyle = glow;
    context.fillRect(0, 0, 32, 32);
    context.globalCompositeOperation = "source-in";
    context.fillStyle = colors.flake;
    context.fillRect(0, 0, 32, 32);

    return canvas;
  }

  // A flake enters at the top of the simulated air, or anywhere between the document heights top and bottom.
  function newFlake(flake, top, bottom) {
    flake = flake || {};
    flake.r = 1 + Math.random() * Math.random() * 3;
    flake.vx = 0;
    flake.vy = 22 + flake.r * 12 + Math.random() * 10;
    flake.drop = 0;
    flake.sway = 0.4 + Math.random() * 0.8;
    flake.phase = Math.random() * 6.3;
    flake.alpha = 0.55 + Math.random() * 0.4;

    // Flakes enter a little beyond the sides too, so the snow is as dense at the edges as in the middle.
    // Nothing starts inside an element or in the sheltered column under one in the simulated air.
    for (var i = 0; i < SPAWN_TRIES; i++) {
      flake.x = scrollX + Math.random() * (viewWidth + 2 * SIDE_MARGIN) - SIDE_MARGIN;
      flake.y = top === undefined ? scrollY - band - 8 - Math.random() * 40 : top + Math.random() * (bottom - top);
      if (!sheltered(flake.x, flake.y)) return flake;
    }
    flake.y = scrollY + viewHeight + band + 100;
    return flake;
  }

  function sheltered(x, y) {
    for (var k = 0; k < ledges.length; k++) {
      var ledge = ledges[k];
      if (x >= ledge.x && x < ledge.x + ledge.w && y >= ledge.y - DEPTH && ledge.bottom > scrollY - band) return true;
    }
    return false;
  }


  function resize() {
    viewWidth = document.documentElement.clientWidth;
    viewHeight = document.documentElement.clientHeight;
    // Soft flakes look the same at one canvas pixel per CSS pixel, and a quarter of the pixels keeps phones smooth.
    sky.width = viewWidth;
    sky.height = viewHeight;
    band = Math.round(viewHeight * BAND);

    var wanted = Math.max(60, Math.min(260, Math.round(viewWidth * viewHeight / 5000)));
    wanted = Math.round(wanted * (1 + 2 * BAND));
    while (flakes.length < wanted) flakes.push(newFlake(null, scrollY - band, scrollY + viewHeight + band));
    flakes.length = wanted;
  }

  // Snow settles only on elements that scroll with the page; fixed and sticky ones shed it.
  function pinned(element) {
    for (var node = element; node && node !== document.body; node = node.parentElement) {
      var position = getComputedStyle(node).position;
      if (position === "fixed" || position === "sticky") return true;
    }
    return false;
  }

  function newLedge(element) {
    var canvas = document.createElement("canvas");
    canvas.style.cssText = "position:absolute;left:0;top:0";

    var ledge = { element: element, x: 0, y: 0, w: 0, h: new Float32Array(0), spill: 0, dirty: true,
      canvas: canvas, context: canvas.getContext("2d"), body: null };
    layer.insertBefore(canvas, layer.firstChild);
    return ledge;
  }

  function resizeLedge(ledge, width) {
    var count = Math.max(1, Math.round(width / CELL));
    var old = ledge.h;
    var fresh = new Float32Array(count);

    if (old.length) {
      for (var i = 0; i < count; i++) fresh[i] = old[Math.min(old.length - 1, Math.floor(i * old.length / count))];
    } else {
      // A ledge first seen already carries a layer of snow, thinning towards its ends.
      for (var j = 0; j < count; j++) fresh[j] = Math.min(DEPTH * 0.75, (Math.min(j, count - 1 - j) + 0.5) * REPOSE);
    }

    ledge.h = fresh;
    ledge.w = width;
    ledge.canvas.width = Math.round(width * scale);
    ledge.canvas.height = Math.round((HEADROOM + MAX_CORNER) * scale);
    ledge.canvas.style.width = width + "px";
    ledge.canvas.style.height = HEADROOM + MAX_CORNER + "px";
    ledge.dirty = true;
  }

  function placeLedge(ledge, x, y) {
    var dx = x - ledge.x;
    var dy = y - ledge.y;
    ledge.x = x;
    ledge.y = y;
    ledge.canvas.style.transform = "translate(" + x + "px," + (y - HEADROOM) + "px)";
    if (!engine) return;

    // Balls resting on a ledge travel with it when the layout above it changes.
    roots.forEach(function (root) {
      if (root.ledge === ledge) Matter.Body.translate(root, { x: dx, y: dy });
    });

    if (ledge.body && Math.abs(ledge.body.bounds.max.x - ledge.body.bounds.min.x - ledge.w) > 0.5) {
      Matter.Composite.remove(engine.world, ledge.body);
      ledge.body = null;
    }

    if (ledge.body) {
      Matter.Body.setPosition(ledge.body, { x: x + ledge.w / 2, y: y + SLAB / 2 });
      return;
    }

    // A thick slab, so a heavy ball landing hard cannot sink through the edge.
    ledge.body = Matter.Bodies.rectangle(x + ledge.w / 2, y + SLAB / 2, ledge.w, SLAB,
      { isStatic: true, friction: 0.6, collisionFilter: { category: ledgeBit(ledge), mask: BALL } });
    Matter.Composite.add(engine.world, ledge.body);
  }

  function ledgeBit(ledge) {
    if (!ledge.bit) ledge.bit = 1 << (FIRST_LEDGE_BIT + nextLedgeBit++ % LEDGE_BITS);
    return ledge.bit;
  }

  // Ledges hold balls from above only. A ball below a ledge's top, such as a snowman standing under a button,
  // passes through it instead of being squeezed out sideways.
  function updateMasks() {
    roots.forEach(function (root) {
      if (root.lift) return;

      var lowest = partsOf(root)[0];
      var mask = BALL;
      ledges.forEach(function (ledge) {
        if (ledge.body && lowest.position.y < ledge.y) mask |= ledge.bit;
      });
      root.collisionFilter.mask = mask;
    });
  }

  function dropLedge(ledge) {
    ledge.canvas.remove();
    if (ledge.body) Matter.Composite.remove(engine.world, ledge.body);
    roots.forEach(function (root) {
      if (root.ledge === ledge) root.ledge = null;
    });
  }

  function measure() {
    measureQueued = false;
    scrollX = window.scrollX;
    scrollY = window.scrollY;
    pageWidth = document.documentElement.clientWidth;
    pageHeight = document.documentElement.scrollHeight;

    var kept = [];
    document.querySelectorAll(LEDGES).forEach(function (element) {
      var box = element.getBoundingClientRect();
      if (box.width < 24 || box.height < 4 || pinned(element)) return;
      // A block inside a bigger snow-holding element, such as the command in the install bar, is covered by it.
      if (element.parentElement.closest(LEDGES)) return;

      var ledge = null;
      for (var i = 0; i < ledges.length; i++) if (ledges[i].element === element) ledge = ledges[i];
      if (!ledge) {
        ledge = newLedge(element);
        ledge.x = box.left + scrollX;
        ledge.y = box.top + scrollY;
      }

      var style = getComputedStyle(element);
      ledge.bottom = box.bottom + scrollY;
      ledge.cornerLeft = Math.min(MAX_CORNER, parseFloat(style.borderTopLeftRadius) || 0);
      ledge.cornerRight = Math.min(MAX_CORNER, parseFloat(style.borderTopRightRadius) || 0);
      if (Math.abs(ledge.w - box.width) > 0.5) resizeLedge(ledge, box.width);
      placeLedge(ledge, box.left + scrollX, box.top + scrollY);
      kept.push(ledge);
    });

    ledges.forEach(function (ledge) {
      if (kept.indexOf(ledge) < 0) dropLedge(ledge);
    });
    ledges = kept;

    // The layout changed under the air: flakes now inside or under an element start over elsewhere.
    flakes.forEach(function (flake) {
      if (sheltered(flake.x, flake.y)) newFlake(flake, scrollY - band, scrollY + viewHeight + band);
    });

  }

  function queueMeasure() {
    if (measureQueued) return;
    measureQueued = true;
    requestAnimationFrame(measure);
  }

  function observe() {
    observer = new ResizeObserver(queueMeasure);
    observer.observe(document.documentElement);
    document.querySelectorAll(LEDGES).forEach(function (element) {
      observer.observe(element);
    });
  }

  function cellAt(ledge, x) {
    return Math.floor((x - ledge.x) / CELL);
  }

  function deposit(ledge, i, amount) {
    if (i < 0 || i >= ledge.h.length) return;
    ledge.h[i] += amount;
    ledge.dirty = true;
  }

  // Snow slides down any step steeper than its angle of repose, and what reaches an end falls off.
  function relax(ledge) {
    var h = ledge.h;
    var moved = 0;

    for (var i = 0; i + 1 < h.length; i++) {
      var step = h[i] - h[i + 1];
      if (Math.abs(step) <= REPOSE) continue;

      var shift = (step - Math.sign(step) * REPOSE) / 2;
      h[i] -= shift;
      h[i + 1] += shift;
      moved += Math.abs(shift);
    }

    var last = h.length - 1;
    spill(ledge, 0, ledge.x - 3);
    if (last > 0) spill(ledge, last, ledge.x + ledge.w + 3);

    return moved > 0.01;
  }

  function spill(ledge, i, x) {
    var over = ledge.h[i] - REPOSE * 0.5;
    if (over <= 0) return;

    ledge.h[i] -= over * 0.3;
    ledge.spill += over * 0.3;
    if (ledge.spill < DEPOSIT) return;

    ledge.spill = 0;
    var flake = flakes[Math.floor(Math.random() * flakes.length)];
    if (!flake) return;
    newFlake(flake);
    flake.x = x;
    flake.y = ledge.y - 2;
    flake.vy *= 0.6;
  }

  function drawLedge(ledge) {
    var context = ledge.context;
    var count = ledge.h.length;
    context.setTransform(scale, 0, 0, scale, 0, 0);
    context.clearRect(0, 0, ledge.w, HEADROOM + MAX_CORNER);

    // Two smoothing passes give the drift an even, soft top.
    var smooth = soften(soften(ledge.h));
    var total = 0;
    for (var i = 0; i < count; i++) total += smooth[i];
    if (total < 0.5) return;

    // The drift lies flush on the element's top edge. Over a rounded corner it follows the curve down, and
    // towards each end it rounds off like a cushion instead of ending in a straight slope.
    var left = ledge.cornerLeft;
    var right = ledge.cornerRight;
    var reachLeft = Math.min(ledge.w / 3, left + 10);
    var reachRight = Math.min(ledge.w / 3, right + 10);
    var heightLeft = smooth[Math.min(count - 1, Math.floor(reachLeft / CELL))];
    var heightRight = smooth[Math.max(0, count - 1 - Math.floor(reachRight / CELL))];
    var base = new Float32Array(count + 1);
    var top = new Float32Array(count + 1);

    for (var j = 0; j <= count; j++) {
      var x = Math.min(ledge.w, j * CELL);
      var height = j < count ? (j > 0 ? (smooth[j - 1] + smooth[j]) / 2 : smooth[0]) : smooth[count - 1];
      if (x < reachLeft) height = heightLeft * cushion(x / reachLeft);
      if (ledge.w - x < reachRight) height = Math.min(height, heightRight * cushion((ledge.w - x) / reachRight));
      base[j] = HEADROOM + cornerDrop(x, left) + cornerDrop(ledge.w - x, right);
      top[j] = base[j] - Math.min(HEADROOM - 2, height);
    }

    var fill = context.createLinearGradient(0, HEADROOM - DEPTH * 1.5, 0, HEADROOM);
    fill.addColorStop(0, colors.top);
    fill.addColorStop(1, colors.bottom);

    context.beginPath();
    traceTop(context, top, ledge.w);
    for (var k = count; k >= 0; k--) context.lineTo(Math.min(ledge.w, k * CELL), base[k] + 1);
    context.closePath();
    context.fillStyle = fill;
    context.fill();

    context.beginPath();
    traceTop(context, top, ledge.w);
    context.strokeStyle = colors.edge;
    context.lineWidth = 1;
    context.stroke();
  }

  function soften(h) {
    var count = h.length;
    var out = new Float32Array(count);
    for (var i = 0; i < count; i++) {
      var left = i > 0 ? h[i - 1] : h[i];
      var right = i + 1 < count ? h[i + 1] : h[i];
      out[i] = (left + 2 * h[i] + right) / 4;
    }
    return out;
  }

  // Rises from 0 to 1 with a vertical start and a flat finish: a quarter ellipse.
  function cushion(t) {
    var u = 1 - Math.max(0, Math.min(1, t));
    return Math.sqrt(1 - u * u);
  }

  function cornerDrop(x, radius) {
    if (x >= radius) return 0;
    var u = radius - Math.max(0, x);
    return radius - Math.sqrt(radius * radius - u * u);
  }


  // A quadratic curve through the midpoints of the columns gives the drift a rounded outline.
  function traceTop(context, top, width) {
    context.moveTo(0, top[0]);
    for (var j = 1; j < top.length; j++) {
      var x = Math.min(width, j * CELL);
      var previous = Math.min(width, (j - 1) * CELL);
      context.quadraticCurveTo(previous, top[j - 1], (previous + x) / 2, (top[j - 1] + top[j]) / 2);
    }
    context.lineTo(width, top[top.length - 1]);
  }


  // Scrolling moves the simulated air along the page. Flakes it leaves behind fill the part it newly covers, as
  // flakes of the snow falling everywhere would.
  function moveFlakes(seconds, scrolledY) {
    var reach = hand.touch ? FLAKE_REACH * 1.4 : FLAKE_REACH;
    var calm = Math.pow(0.15, seconds);
    var top = scrollY - band;
    var bottom = scrollY + viewHeight + band;
    var newTop = scrolledY < 0 ? top : Math.max(top, bottom - scrolledY);
    var newBottom = scrolledY < 0 ? Math.min(bottom, top - scrolledY) : bottom;

    flakes.forEach(function (flake) {
      var fromX = flake.x;
      var fromY = flake.y;

      if (hand.solid && push > 0) breathe(flake, reach, seconds);

      flake.phase += seconds * flake.sway;
      flake.x += (Math.sin(flake.phase) * 10 + flake.vx) * seconds;
      flake.y += (flake.vy + flake.drop) * seconds;
      flake.vx *= calm;
      flake.drop *= calm;

      var left = flake.y < top - 60 || (flake.y > bottom + 8 && scrolledY < 0);
      if (left && scrolledY !== 0) {
        newFlake(flake, newTop, newBottom);
        return;
      }
      if (left || flake.y > bottom + 8 || flake.x < scrollX - SIDE_MARGIN - 20 ||
          flake.x > scrollX + viewWidth + SIDE_MARGIN + 20) {
        newFlake(flake);
        return;
      }

      if (collide(flake, fromX, fromY)) newFlake(flake);
    });
  }

  // The pointer blows nearby flakes away from it, more so the closer they are, up to a speed that the air then
  // takes away again, so they scatter and drift back into falling.
  function breathe(flake, reach, seconds) {
    var dx = flake.x - hand.x;
    var dy = flake.y - hand.y;
    var distance = Math.sqrt(dx * dx + dy * dy);
    if (distance >= reach || distance < 0.1) return;

    var closeness = 1 - distance / reach;
    var gain = FLAKE_PUSH * push * closeness * closeness * seconds;
    var limit = FLAKE_SPEED * push;
    flake.vx = Math.max(-limit, Math.min(limit, flake.vx + dx / distance * gain));
    flake.drop = Math.max(-limit, Math.min(limit, flake.drop + dy / distance * gain));
  }


  // Every snow-holding element is solid for flakes. A flake reaching its top settles there, or melts once
  // the drift is full; one meeting a side slides down along it; one the element moved over, because the layout
  // changed, melts.
  function collide(flake, fromX, fromY) {
    var x = flake.x;
    var y = flake.y;

    for (var k = 0; k < ledges.length; k++) {
      var ledge = ledges[k];
      if (x < ledge.x || x >= ledge.x + ledge.w || y >= ledge.bottom) continue;

      var i = cellAt(ledge, x);
      var surface = ledge.y - ledge.h[i];
      if (y < surface) continue;

      var outside = fromX < ledge.x || fromX >= ledge.x + ledge.w;
      if (outside && fromY >= ledge.y - DEPTH) {
        flake.x = fromX < ledge.x ? ledge.x - 0.5 : ledge.x + ledge.w + 0.5;
        flake.vx = 0;
        continue;
      }

      if (fromY < surface + 2 && ledge.h[i] < DEPTH) settle(ledge, i, flake.r);
      return true;
    }

    return false;
  }

  function settle(ledge, i, radius) {
    deposit(ledge, i, DEPOSIT * 0.5 / CELL * radius);
    deposit(ledge, i - 1, DEPOSIT * 0.25 / CELL * radius);
    deposit(ledge, i + 1, DEPOSIT * 0.25 / CELL * radius);
  }


  // The pointer is a round body moving through the snow. Snow it overlaps is moved, a little at a time, to just
  // outside it on the side it is heading for, so it leaves a soft furrow with a bank in front.
  function plough() {
    var radius = hand.touch ? TOUCH_RADIUS : MOUSE_RADIUS;

    ledges.forEach(function (ledge) {
      if (hand.x + radius < ledge.x || hand.x - radius > ledge.x + ledge.w) return;
      if (hand.y + radius < ledge.y - HEADROOM || hand.y - radius > ledge.y) return;

      var first = Math.max(0, cellAt(ledge, hand.x - radius));
      var last = Math.min(ledge.h.length - 1, cellAt(ledge, hand.x + radius));
      var heading = Math.abs(hand.vx) > 0.3 ? Math.sign(hand.vx) : 0;
      var bank = { "-1": 0, "1": 0 };

      for (var i = first; i <= last; i++) {
        var dx = ledge.x + (i + 0.5) * CELL - hand.x;
        if (Math.abs(dx) >= radius) continue;

        var bottom = hand.y + Math.sqrt(radius * radius - dx * dx);
        var overlap = Math.min(ledge.h[i], bottom - (ledge.y - ledge.h[i]));
        if (overlap <= 0) continue;

        var taken = overlap * 0.35;
        ledge.h[i] -= taken;
        bank[heading || (dx < 0 ? -1 : 1)] += taken;
      }

      [-1, 1].forEach(function (side) {
        if (!bank[side]) return;
        var target = cellAt(ledge, hand.x + side * (radius + CELL));
        if (target < 0 || target >= ledge.h.length) return;
        deposit(ledge, target, bank[side]);
        if (heading === side) clump(ledge, target, side);
      });

      ledge.dirty = true;
    });
  }

  // A bank pushed up high enough rolls over into a small ball.
  function clump(ledge, i, side) {
    if (!engine || ballCount() >= MAX_BALLS) return;

    var x = ledge.x + (i + 0.5) * CELL;
    for (var k = 0; k < roots.length; k++) {
      if (Math.abs(roots[k].position.x - x) < 60 && Math.abs(roots[k].position.y - ledge.y) < 120) return;
    }

    var needed = Math.PI * SEED_RADIUS * SEED_RADIUS / CELL;
    var floor = DEPTH * 0.4;
    var first = Math.max(0, i - 3);
    var last = Math.min(ledge.h.length - 1, i + 3);
    var excess = 0;
    for (var j = first; j <= last; j++) excess += Math.max(0, ledge.h[j] - floor);
    if (ledge.h[i] < DEPTH * 1.6 || excess < needed) return;

    for (var n = first; n <= last; n++) {
      var share = Math.max(0, ledge.h[n] - floor) / excess * needed;
      ledge.h[n] -= share;
    }

    var ball = addBall(x, ledge.y - SEED_RADIUS, SEED_RADIUS);
    Matter.Body.setVelocity(ball, { x: side * Math.min(BALL_SPEED * push, Math.abs(hand.vx) * 0.5), y: 0 });
    ledge.dirty = true;
  }

  function ballCount() {
    return roots.reduce(function (sum, root) {
      return sum + partsOf(root).length;
    }, 0);
  }

  function partsOf(root) {
    return root.parts.length > 1 ? root.parts.slice(1) : [root];
  }

  function ballFilter() {
    return { category: BALL, mask: BALL };
  }

  function addBall(x, y, radius) {
    var ball = Matter.Bodies.circle(x, y, radius, {
      friction: 0.5, frictionStatic: 1, frictionAir: 0.015, restitution: 0.05, density: 0.0012,
      collisionFilter: ballFilter()
    });
    ball.snowball = true;
    ball.element = document.createElement("div");
    ball.element.style.cssText = "position:absolute;left:0;top:0;border-radius:50%;" +
      "background:" + colors.ball + ";box-shadow:0 2px 6px rgba(0, 0, 0, 0.35)";
    ball.drawnRadius = 0;
    ball.ledge = null;
    ball.ledgeTick = 0;
    ball.stick = 0;
    ball.stickTo = null;
    ball.lift = null;
    ball.handTick = -Infinity;
    layer.appendChild(ball.element);

    Matter.Composite.add(engine.world, ball);
    roots.push(ball);
    return ball;
  }

  function removeRoot(root) {
    partsOf(root).forEach(function (part) {
      part.element.remove();
    });
    Matter.Composite.remove(engine.world, root);
    roots.splice(roots.indexOf(root), 1);
  }

  // A rolling ball takes all the snow under its footprint and grows by exactly that much, leaving a bare track.
  function gather(root) {
    var ledge = root.ledge;
    if (!ledge || root.parts.length > 1 || Math.abs(root.velocity.x) < 0.05) return;

    var radius = root.circleRadius;
    var target = root.grow || radius;
    var reach = Math.max(CELL, radius * 0.6);
    var first = Math.max(0, cellAt(ledge, root.position.x - reach));
    var last = Math.min(ledge.h.length - 1, cellAt(ledge, root.position.x + reach));
    var room = Math.PI * (MAX_RADIUS * MAX_RADIUS - target * target) / CELL;
    var taken = 0;

    for (var i = first; i <= last && taken < room; i++) {
      var take = Math.min(ledge.h[i], room - taken);
      ledge.h[i] -= take;
      taken += take;
    }
    if (taken <= 0) return;

    ledge.dirty = true;
    var grown = Math.sqrt(target * target + taken * CELL / Math.PI);
    if (root.grow) {
      root.grow = grown;
      return;
    }

    var factor = grown / radius;
    var velocity = { x: root.velocity.x / (factor * factor), y: root.velocity.y };
    Matter.Body.scale(root, factor, factor);
    Matter.Body.translate(root, { x: 0, y: radius - grown });
    Matter.Body.setVelocity(root, velocity);
  }

  function sizeOf(ball) {
    return ball.grow || ball.circleRadius;
  }

  // Two loose balls that touch become one with their combined snow, if that stays within the largest size. The
  // smaller is absorbed: the larger takes the shared momentum and eases to the combined size and centre.
  function merge(a, b) {
    if (roots.indexOf(a) < 0 || roots.indexOf(b) < 0) return;

    var big = sizeOf(a) >= sizeOf(b) ? a : b;
    var small = big === a ? b : a;
    var bigArea = sizeOf(big) * sizeOf(big);
    var smallArea = sizeOf(small) * sizeOf(small);
    var total = bigArea + smallArea;

    Matter.Body.setVelocity(big, {
      x: (big.velocity.x * bigArea + small.velocity.x * smallArea) / total,
      y: (big.velocity.y * bigArea + small.velocity.y * smallArea) / total
    });
    var shift = big.shift || { x: 0, y: 0 };
    big.shift = {
      x: shift.x + (small.position.x - big.position.x) * smallArea / total,
      y: shift.y + (small.position.y - big.position.y) * smallArea / total
    };
    big.grow = Math.sqrt(total);

    Matter.Composite.remove(engine.world, small);
    roots.splice(roots.indexOf(small), 1);
    fading.push({ element: small.element, x: small.position.x, y: small.position.y, r: small.circleRadius, into: big, age: 0 });
  }

  function ease(root) {
    if (root.shift) {
      var dx = root.shift.x * MERGE_EASE;
      var dy = root.shift.y * MERGE_EASE;
      Matter.Body.translate(root, { x: dx, y: dy });
      root.shift.x -= dx;
      root.shift.y -= dy;
      if (Math.abs(root.shift.x) + Math.abs(root.shift.y) < 0.1) root.shift = null;
    }

    if (root.grow) {
      var radius = root.circleRadius;
      var next = radius + (root.grow - radius) * MERGE_EASE;
      if (root.grow - next < 0.05) {
        next = root.grow;
        root.grow = 0;
      }

      var velocity = { x: root.velocity.x, y: root.velocity.y };
      Matter.Body.scale(root, next / radius, next / radius);
      Matter.Body.setVelocity(root, velocity);
    }
  }

  function noteContacts(event) {
    event.pairs.forEach(function (pair) {
      var a = pair.bodyA;
      var b = pair.bodyB;

      if (a.snowball && b.snowball) {
        touching.push([a, b]);
        var combined = Math.sqrt(sizeOf(a) * sizeOf(a) + sizeOf(b) * sizeOf(b));
        if (a.parent === a && b.parent === b && combined <= MAX_RADIUS) {
          merges.push([a, b]);
          return;
        }
        consider(a, b);
        consider(b, a);
        return;
      }

      var ball = a.snowball ? a : b.snowball ? b : null;
      var other = ball === a ? b : a;
      if (!ball) return;

      for (var i = 0; i < ledges.length; i++) {
        if (ledges[i].body === other && ball.position.y < ledges[i].y) {
          ball.parent.ledge = ledges[i];
          ball.parent.ledgeTick = tick;
        }
      }
    });
  }

  // A smaller ball resting on top of a bigger one, nearly upright and moving with it, sticks to it.
  function consider(upper, lower) {
    if (!canStack(upper, lower)) return;

    var below = lower.parent;

    var dx = upper.position.x - lower.position.x;
    var dy = lower.position.y - upper.position.y;
    if (dy <= 0 || dy / Math.sqrt(dx * dx + dy * dy) < 0.85) return;

    var relative = Math.hypot(upper.velocity.x - below.velocity.x, upper.velocity.y - below.velocity.y);
    if (relative > 1.2) return;

    upper.stickTo = lower;
    upper.stickSeen = true;
  }

  function topOf(root) {
    var parts = partsOf(root);
    return parts[parts.length - 1];
  }

  function canStack(upper, lower) {
    var below = lower.parent;
    var parts = partsOf(below);
    if (upper.parent !== upper || upper.lift || parts.length >= 3 || topOf(below) !== lower) return false;
    if (upper.circleRadius >= lower.circleRadius * 0.9) return false;
    return parts.length > 1 || !roots.some(function (root) {
      return root.parts.length > 1;
    });
  }

  // A smaller ball pushed into a bigger one that it cannot merge with rolls up onto it, the way a pushed snowball
  // climbs a heavier one. While it rolls up it is carried along an arc to the top and the bigger one is not shoved.
  function startLift(small, big) {
    var root = big.parent;
    Matter.Body.setPosition(root, { x: root.before.x + root.before.vx, y: root.before.y + root.before.vy });
    Matter.Body.setVelocity(root, { x: root.before.vx, y: root.before.vy });

    small.collisionFilter.mask = 0;
    small.lift = {
      onto: big,
      angle: Math.atan2(small.position.x - big.position.x, big.position.y - small.position.y),
      age: 0
    };
  }

  function lift(small) {
    var big = small.lift.onto;
    if (roots.indexOf(big.parent) < 0) {
      small.lift = null;
      return;
    }

    small.lift.age++;
    var done = Math.min(1, small.lift.age / LIFT_STEPS);
    var eased = done * done * (3 - 2 * done);
    var angle = small.lift.angle * (1 - eased);
    var reach = small.circleRadius + big.circleRadius;
    Matter.Body.setPosition(small, {
      x: big.position.x + Math.sin(angle) * reach,
      y: big.position.y - Math.cos(angle) * reach
    });
    Matter.Body.setVelocity(small, { x: big.parent.velocity.x, y: big.parent.velocity.y });
    if (done < 1) return;

    small.lift = null;
    stack(small, big);
  }

  function stack(upper, lower) {
    var below = lower.parent;
    var parts = partsOf(below);
    var velocity = { x: below.velocity.x, y: below.velocity.y };

    Matter.Composite.remove(engine.world, below);
    Matter.Composite.remove(engine.world, upper);
    roots.splice(roots.indexOf(below), 1);
    roots.splice(roots.indexOf(upper), 1);

    // Packed snow sinks a little into the ball below it.
    var dx = upper.position.x - lower.position.x;
    var dy = upper.position.y - lower.position.y;
    var distance = Math.sqrt(dx * dx + dy * dy);
    var wanted = (upper.circleRadius + lower.circleRadius) * 0.92;
    Matter.Body.setPosition(upper, { x: lower.position.x + dx / distance * wanted, y: lower.position.y + dy / distance * wanted });

    forgetContacts(parts.concat(upper));
    var snowman = Matter.Body.create({
      parts: parts.concat(upper),
      friction: 0.5, frictionStatic: 1, frictionAir: 0.02, restitution: 0,
      collisionFilter: ballFilter()
    });

    // A stack stays upright: it slides when pushed instead of tipping over.
    Matter.Body.setInertia(snowman, Infinity);
    Matter.Body.setVelocity(snowman, velocity);
    snowman.ledge = below.ledge;
    snowman.ledgeTick = below.ledgeTick;
    Matter.Composite.add(engine.world, snowman);
    roots.push(snowman);

    if (parts.length === 2) addFace(upper);
  }

  // matter.js caches each contact together with the body it moves. Contacts of balls that just became parts of a
  // snowman would keep moving the loose ball instead of the snowman, letting it sink through the ledge.
  function forgetContacts(bodies) {
    var pairs = engine.pairs;
    pairs.list = pairs.list.filter(function (pair) {
      var stale = bodies.indexOf(pair.bodyA) >= 0 || bodies.indexOf(pair.bodyB) >= 0;
      if (stale) delete pairs.table[pair.id];
      return !stale;
    });
  }

  function addFace(head) {
    var face = '<span style="position:absolute;left:30%;top:36%;width:11%;height:11%;border-radius:50%;background:' + colors.coal + '"></span>' +
      '<span style="position:absolute;left:59%;top:36%;width:11%;height:11%;border-radius:50%;background:' + colors.coal + '"></span>' +
      '<span style="position:absolute;left:44%;top:54%;width:24%;height:9%;border-radius:0 50% 50% 0;background:' + colors.carrot + '"></span>';
    head.element.innerHTML = face;
  }

  function startPhysics() {
    Matter = window.Matter;
    if (!Matter || engine || !running) return;

    engine = Matter.Engine.create();
    Matter.Events.on(engine, "collisionStart", noteContacts);
    Matter.Events.on(engine, "collisionActive", noteContacts);

    ledges.forEach(function (ledge) {
      ledge.body = null;
      placeLedge(ledge, ledge.x, ledge.y);
    });
  }

  function loadPhysics() {
    if (!interactive.matches) return;
    if (window.Matter) return startPhysics();

    var loader = document.createElement("script");
    loader.src = new URL("matter.min.js", script.src).href;
    loader.async = true;
    loader.onload = startPhysics;
    document.head.appendChild(loader);
  }

  // Where the pointer, moving from (x0, y0) to (x1, y1), first comes within reach of a ball part: the share of the
  // move done by then and the contact point, or null if it never does. Sweeping the whole move, rather than looking
  // only at where the pointer ends up, keeps a fast pointer from skipping past a ball or landing inside it.
  function sweep(part, x0, y0, x1, y1, reach) {
    var dx = x1 - x0;
    var dy = y1 - y0;
    var fx = x0 - part.position.x;
    var fy = y0 - part.position.y;
    var range = part.circleRadius + reach;
    var a = dx * dx + dy * dy;
    var b = fx * dx + fy * dy;
    var c = fx * fx + fy * fy - range * range;
    if (c <= 0) return { at: 0, x: x0, y: y0 };

    var root = b * b - a * c;
    if (a === 0 || b >= 0 || root < 0) return null;

    var at = (-b - Math.sqrt(root)) / a;
    if (at > 1) return null;
    return { at: at, x: x0 + dx * at, y: y0 + dy * at };
  }

  // A moving pointer that meets a ball hands it the part of its velocity that points into the ball, so the ball
  // rolls on ahead of the pointer in the direction it moves. Balls roll along ledges, so only the sideways part
  // counts, and bigger balls and snowmen weigh more and move less. A pointer that rests or moves away from a ball
  // never pushes it, so a pointer that overtakes or stops inside a ball cannot send it back the way it came.
  function pushBalls(x0, y0, x1, y1) {
    if (!hand.solid || push <= 0) return;
    var reach = (hand.touch ? TOUCH_RADIUS : MOUSE_RADIUS) + BALL_REACH;
    var moveX = x1 - x0;
    var moveY = y1 - y0;
    var moved = Math.hypot(moveX, moveY);
    if (moved < 0.3) return;

    roots.forEach(function (root) {
      if (root.lift) return;

      var first = null;
      var touched = null;
      var size = 0;
      partsOf(root).forEach(function (part) {
        var contact = sweep(part, x0, y0, x1, y1, reach);
        if (contact && (!first || contact.at < first.at)) {
          first = contact;
          touched = part;
        }
        size += sizeOf(part) * sizeOf(part);
      });
      if (!first) return;

      // From the contact point into the ball; from inside the ball, along the move.
      var nx = touched.position.x - first.x;
      var ny = touched.position.y - first.y;
      var apart = Math.hypot(nx, ny);
      if (apart < touched.circleRadius) {
        nx = moveX;
        ny = moveY;
        apart = moved;
      }
      var into = (moveX * nx + moveY * ny) / apart;
      if (into <= 0) return;

      var heft = Math.sqrt(size) / SEED_RADIUS;
      var speed = into * (nx / apart) * push / heft;
      touched.handTick = tick;
      if (Math.abs(speed) <= Math.abs(root.velocity.x) && Math.sign(speed) === Math.sign(root.velocity.x)) return;

      Matter.Body.setVelocity(root, { x: speed, y: root.velocity.y });
    });
  }

  function physics(milliseconds) {
    backlog = Math.min(backlog + milliseconds, STEP * 3);
    var steps = Math.floor(backlog / STEP);
    backlog -= steps * STEP;

    // The pointer's path since the last step is split across this frame's steps. A frame too short for a step
    // leaves its path to the next one, so no part of a fast move skips the balls.
    if (!hand.solid) {
      hand.sweptX = hand.x;
      hand.sweptY = hand.y;
    }
    var fromX = hand.sweptX;
    var fromY = hand.sweptY;
    if (steps) {
      hand.sweptX = hand.x;
      hand.sweptY = hand.y;
    }

    for (var s = 0; s < steps; s++) {
      var from = s / steps;
      var to = (s + 1) / steps;
      pushBalls(fromX + (hand.x - fromX) * from, fromY + (hand.y - fromY) * from,
        fromX + (hand.x - fromX) * to, fromY + (hand.y - fromY) * to);

      tick++;
      roots.forEach(function (root) {
        partsOf(root).forEach(function (part) {
          part.stickSeen = false;
        });
      });
      roots.forEach(function (root) {
        root.before = { x: root.position.x, y: root.position.y, vx: root.velocity.x, vy: root.velocity.y };
      });
      touching = [];
      updateMasks();
      Matter.Engine.update(engine, STEP);

      touching.forEach(function (pair) {
        var small = pair[0].circleRadius < pair[1].circleRadius ? pair[0] : pair[1];
        var big = small === pair[0] ? pair[1] : pair[0];
        // A ball pushed against any part of a snowman climbs to its top.
        if (big.parent !== big) big = topOf(big.parent);
        if (tick - small.handTick > 10 || !canStack(small, big)) return;
        if (big.parent !== big || Math.hypot(sizeOf(small), sizeOf(big)) > MAX_RADIUS) startLift(small, big);
      });

      merges.forEach(function (pair) {
        merge(pair[0], pair[1]);
      });
      merges = [];

      roots.slice().forEach(function (root) {
        if (tick - root.ledgeTick > 2) root.ledge = null;
        if (root.position.y > pageHeight + 200) return removeRoot(root);
        if (root.bounds.max.x < 0 || root.bounds.min.x > pageWidth) return removeRoot(root);

        if (root.lift) return lift(root);

        gather(root);
        if (root.parts.length > 1) return;

        ease(root);

        root.stick = root.stickSeen ? root.stick + 1 : 0;
        if (root.stick >= STICK_TICKS && roots.indexOf(root.stickTo.parent) >= 0) stack(root, root.stickTo);
      });
    }
  }

  function drawSky() {
    skyContext.clearRect(0, 0, viewWidth, viewHeight);
    flakes.forEach(function (flake) {
      var size = flake.r * 3;
      skyContext.globalAlpha = flake.alpha;
      var x = flake.x - scrollX;
      var y = flake.y - scrollY;
      if (y < -size || y > viewHeight + size) return;
      skyContext.drawImage(sprite, x - size / 2, y - size / 2, size, size);
    });
    skyContext.globalAlpha = 1;
  }

  function drawBalls(milliseconds) {
    fading = fading.filter(function (ball) {
      ball.age += milliseconds;
      var progress = Math.min(1, ball.age / MERGE_TIME);
      var radius = ball.r * (1 - progress);
      var x = ball.x + (ball.into.position.x - ball.x) * progress;
      var y = ball.y + (ball.into.position.y - ball.y) * progress;
      ball.element.style.width = ball.element.style.height = 2 * radius + "px";
      ball.element.style.transform = "translate(" + (x - radius) + "px," + (y - radius) + "px)";
      if (progress < 1) return true;
      ball.element.remove();
      return false;
    });

    roots.forEach(function (root) {
      partsOf(root).forEach(function (part) {
        var radius = part.circleRadius;
        if (Math.abs(part.drawnRadius - radius) > 0.05) {
          part.element.style.width = part.element.style.height = 2 * radius + "px";
          part.drawnRadius = radius;
        }
        part.element.style.transform = "translate(" + (part.position.x - radius) + "px," + (part.position.y - radius) + "px)";
      });
    });
  }

  function frame(now) {
    frameId = 0;
    if (!running) return;

    var milliseconds = Math.min(50, now - lastTime);
    lastTime = now;
    var scrolledY = window.scrollY - scrollY;
    scrollX = window.scrollX;
    scrollY = window.scrollY;

    var x = hand.clientX + scrollX;
    var y = hand.clientY + scrollY;
    hand.solid = hand.inside && (hand.touch || now > hand.quietUntil);
    hand.vx = (x - hand.x) * STEP / Math.max(1, milliseconds);
    hand.vy = (y - hand.y) * STEP / Math.max(1, milliseconds);
    hand.x = x;
    hand.y = y;

    moveFlakes(milliseconds / 1000, scrolledY);
    if (hand.solid) plough();
    if (engine) physics(milliseconds);

    ledges.forEach(function (ledge) {
      if (relax(ledge)) ledge.dirty = true;
      if (!ledge.dirty) return;
      ledge.dirty = false;
      drawLedge(ledge);
    });
    drawSky();
    drawBalls(milliseconds);

    frameId = requestAnimationFrame(frame);
  }

  function resume() {
    if (!running || frameId || document.hidden) return;
    lastTime = performance.now();
    frameId = requestAnimationFrame(frame);
  }

  function pointAt(clientX, clientY, touch) {
    if (!interactive.matches) return;
    if (clientX === hand.clientX && clientY === hand.clientY && hand.inside) return;
    hand.clientX = clientX;
    hand.clientY = clientY;
    hand.touch = touch;
    if (!hand.inside) {
      hand.x = hand.sweptX = clientX + window.scrollX;
      hand.y = hand.sweptY = clientY + window.scrollY;
    }
    hand.inside = true;
    hand.quietUntil = 0;
  }

  function listen() {
    // Mouse and pen push snow on plain movement. Fingers are followed through passive touch events, which keep
    // arriving while the page scrolls under them.
    addEventListener("pointermove", function (event) {
      if (event.pointerType !== "touch") pointAt(event.clientX, event.clientY, false);
    }, { passive: true });
    addEventListener("touchstart", function (event) {
      pointAt(event.touches[0].clientX, event.touches[0].clientY, true);
    }, { passive: true });
    addEventListener("touchmove", function (event) {
      pointAt(event.touches[0].clientX, event.touches[0].clientY, true);
    }, { passive: true });
    addEventListener("touchend", function (event) {
      if (!event.touches.length) hand.inside = false;
    }, { passive: true });
    addEventListener("touchcancel", function () {
      hand.inside = false;
    }, { passive: true });
    document.addEventListener("mouseout", function (event) {
      if (!event.relatedTarget) hand.inside = false;
    });
    addEventListener("blur", function () {
      hand.inside = false;
    });

    // Scrolling moves the page under a resting mouse; that must not sweep it through the snow.
    addEventListener("scroll", function () {
      if (!hand.touch) hand.quietUntil = performance.now() + 250;
    }, { passive: true });

    addEventListener("resize", function () {
      resize();
      queueMeasure();
    });
    addEventListener("load", queueMeasure);
    document.addEventListener("visibilitychange", resume);
  }

  function start() {
    if (running || reduceMotion.matches) return;
    running = true;

    layer = document.createElement("div");
    layer.setAttribute("aria-hidden", "true");
    // Balls leaving past a side are clipped instead of widening the page.
    layer.style.cssText = "position:absolute;left:0;top:0;width:100%;height:0;overflow-x:clip;z-index:0;pointer-events:none";
    sky = document.createElement("canvas");
    sky.setAttribute("aria-hidden", "true");
    sky.style.cssText = "position:fixed;left:0;top:0;width:100%;height:100%;z-index:0;pointer-events:none";
    skyContext = sky.getContext("2d");
    pickColors();
    document.body.appendChild(layer);
    document.body.appendChild(sky);

    resize();
    measure();
    observe();
    resume();
    loadPhysics();
  }

  function stop() {
    running = false;
    if (frameId) cancelAnimationFrame(frameId);
    frameId = 0;
    if (observer) observer.disconnect();
    if (layer) layer.remove();
    if (sky) sky.remove();

    ledges = [];
    roots = [];
    merges = [];
    fading = [];
    engine = null;
  }

  listen();

  interactive.addEventListener("change", function () {
    if (!interactive.matches) hand.inside = false;
    else if (running) loadPhysics();
  });
  reduceMotion.addEventListener("change", function () {
    if (reduceMotion.matches) stop();
    else start();
  });
  start();
})();
