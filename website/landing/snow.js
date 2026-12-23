// Seasonal snow for the landing page. Flakes fall over the page and settle along the bottom of the viewport and
// on the top edges of a few page elements. Pressing on snow turns the pointer into a solid body: moving it
// through snow starts a snowball, and pushing a ball rolls it on, picking up exactly the snow it passes over.
// A ball pushed against a bigger one rolls up its side and, if it arrives gently, stays on top; a stack of
// three becomes a snowman. Pointer input is taken only where snow or a ball lies.
(function () {
  "use strict";

  var COLUMN = 4;
  var LEDGES = ".actions a, video, .note, pre, table";
  var GRAVITY = 1400;
  var SUBSTEPS = 4;
  var MAX_BALLS = 10;
  var SEED_RADIUS = 5;
  var BALL_REACH = 24;
  var STACK_GAP = 0.86;
  var CLIMB_RATIO = 0.95;
  var STICK_ANGLE = 0.8;
  var STICK_SPEED = 160;
  var KNOCK_SPEED = 320;
  var CLIMB_SPEED = 420;
  var PRESS = 20;
  var ROLL_DECEL = 220;
  var CLUMP_AREA = 10;
  var MAX_CLUMPS = 40;

  var reduceMotion = matchMedia("(prefers-reduced-motion: reduce)");
  var darkScheme = matchMedia("(prefers-color-scheme: dark)");

  var canvas = document.createElement("canvas");
  canvas.setAttribute("aria-hidden", "true");
  canvas.style.cssText = "position:fixed;inset:0;width:100%;height:100%;pointer-events:none;z-index:50";
  var ctx = canvas.getContext("2d");

  var width = 0;
  var height = 0;
  var scale = 1;
  var scrollTop = 0;
  var headerBottom = 0;
  var maxRadius = 30;

  var ground = null;
  var ledges = [];
  var flakes = [];
  var clumps = [];
  var balls = [];
  var pointer = null;
  var settling = false;

  var colors = null;
  var groundFill = null;

  var frame = 0;
  var lastTime = 0;
  var clock = 0;
  var measureQueued = true;

  function pickColors() {
    colors = darkScheme.matches ? {
      flake: "rgba(240, 244, 255, 0.85)", flakeEdge: null,
      snowTop: "#eef2f9", snowBottom: "#c9d3e2", snowEdge: null,
      ballLight: "#ffffff", ballDark: "#bcc7d8", speck: "rgba(120, 138, 168, 0.45)",
      coal: "#202020", carrot: "#f0882a", stick: "#8a5a32"
    } : {
      flake: "#ffffff", flakeEdge: "rgba(105, 120, 150, 0.45)",
      snowTop: "#ffffff", snowBottom: "#e2e8f1", snowEdge: "rgba(120, 136, 165, 0.55)",
      ballLight: "#ffffff", ballDark: "#cdd6e3", speck: "rgba(110, 128, 160, 0.4)",
      coal: "#26231f", carrot: "#e8761a", stick: "#6b4423"
    };
    groundFill = null;
  }

  // A field is a strip of snow columns resting on a horizontal edge: the bottom of the viewport, or the top of a
  // page element, whose position is kept in document coordinates.
  function newField(left, span, fixed) {
    var columns = Math.max(2, Math.round(span / COLUMN) + 1);
    return {
      left: left, span: span, step: span / (columns - 1), fixed: fixed, top: 0, element: null,
      cells: new Float32Array(columns), caps: new Float32Array(columns), spill: [0, 0]
    };
  }

  function base(field) {
    return field.fixed ? height : field.top - scrollTop;
  }

  function covers(field, x) {
    return x >= field.left && x <= field.left + field.span;
  }

  function visible(field) {
    var y = base(field);
    return y > headerBottom && y < height + 2;
  }

  function heightAt(field, x) {
    var last = field.cells.length - 1;
    var position = Math.max(0, Math.min(last, (x - field.left) / field.step));
    var left = Math.floor(position);
    var right = Math.min(last, left + 1);
    return field.cells[left] + (field.cells[right] - field.cells[left]) * (position - left);
  }

  function surface(field, x) {
    return base(field) - heightAt(field, x);
  }

  function column(field, x) {
    return Math.max(0, Math.min(field.cells.length - 1, Math.round((x - field.left) / field.step)));
  }

  function resample(from, field) {
    var last = field.cells.length - 1;
    for (var i = 0; i <= last; i++) {
      field.cells[i] = Math.min(field.caps[i], from[Math.round(i * (from.length - 1) / last)]);
    }
  }

  function dust(field) {
    var last = field.cells.length - 1;
    for (var i = 0; i <= last; i++) {
      field.cells[i] = Math.min(field.caps[i] * 0.45, field.step * 0.25 * (Math.min(i, last - i) + 0.5));
    }
  }

  // Adds snow at x. A column at its cap passes the snow on toward the nearer end of the field, where a ledge
  // sheds it as a falling clump and the ground lets it melt away.
  function deposit(field, x, area) {
    var i = column(field, x);
    var last = field.cells.length - 1;
    var direction = i < last / 2 ? -1 : 1;
    var amount = area / field.step;

    while (amount > 0 && i >= 0 && i <= last) {
      var room = field.caps[i] - field.cells[i];
      var added = Math.min(room, amount);
      if (added > 0) {
        field.cells[i] += added;
        amount -= added;
      }
      i += direction;
    }

    if (amount > 0 && !field.fixed) spill(field, direction, amount * field.step);
  }

  function spill(field, direction, area) {
    var side = direction < 0 ? 0 : 1;
    field.spill[side] += area;
    while (field.spill[side] >= CLUMP_AREA) {
      field.spill[side] -= CLUMP_AREA;
      if (clumps.length < MAX_CLUMPS && visible(field)) {
        clumps.push({
          x: side ? field.left + field.span + 2 : field.left - 2,
          y: base(field) - 2,
          vx: direction * (15 + Math.random() * 25),
          vy: 0,
          r: Math.sqrt(CLUMP_AREA / Math.PI)
        });
      }
    }
  }

  // Lets snow slide down slopes that are too steep: packed ground snow keeps 40 degree walls, fresh snow on a
  // ledge drifts at 14 degrees, and the ledge's ends drop what slides past them.
  function relax(field) {
    var cells = field.cells;
    var last = cells.length - 1;
    var slope = field.step * (field.fixed ? 0.85 : 0.25);

    for (var i = 0; i < last; i++) {
      var difference = cells[i] - cells[i + 1];
      if (Math.abs(difference) > slope) {
        var move = (difference - Math.sign(difference) * slope) / 2;
        cells[i] -= move;
        cells[i + 1] += move;
      }
    }

    if (field.fixed) return;
    [[0, -1], [last, 1]].forEach(function (end) {
      var excess = cells[end[0]] - slope;
      if (excess > 0) {
        cells[end[0]] -= excess;
        spill(field, end[1], excess * field.step);
      }
    });
  }

  // Removes up to area of snow from the columns nearest x and returns how much it took.
  function take(field, x, area) {
    var center = column(field, x);
    var taken = 0;
    for (var offset = 0; taken < area && offset < 8; offset++) {
      (offset ? [center - offset, center + offset] : [center]).forEach(function (i) {
        if (i < 0 || i >= field.cells.length || taken >= area) return;
        var amount = Math.min(field.cells[i], (area - taken) / field.step);
        field.cells[i] -= amount;
        taken += amount * field.step;
      });
    }
    return taken;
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
    width = document.documentElement.clientWidth;
    height = document.documentElement.clientHeight;
    scale = Math.min(window.devicePixelRatio || 1, 1.5);
    canvas.width = Math.round(width * scale);
    canvas.height = Math.round(height * scale);
    maxRadius = Math.max(36, Math.min(70, width * 0.05));

    var next = newField(0, width, true);
    var deepest = Math.max(8, Math.min(22, height * 0.025, width * 0.025));
    for (var i = 0; i < next.caps.length; i++) {
      next.caps[i] = deepest * (0.8 + 0.12 * Math.sin(i * 0.05) + 0.08 * Math.sin(i * 0.17 + 2));
      next.cells[i] = next.caps[i] * (0.62 + 0.1 * Math.sin(i * 0.09 + 1));
    }
    if (ground) resample(ground.cells, next);
    rehome(ground, next);
    ground = next;

    var wanted = reduceMotion.matches ? 0 : Math.min(260, Math.round(width * height / 5000));
    while (flakes.length < wanted) flakes.push(newFlake(true));
    flakes.length = wanted;

    groundFill = null;
    measureQueued = true;
    wake();
  }

  function rehome(from, to) {
    balls.forEach(function (ball) {
      if (ball.field === from) ball.field = to;
    });
  }

  function measure() {
    measureQueued = false;
    scrollTop = window.scrollY;
    var bar = document.querySelector(".bar");
    headerBottom = bar ? Math.max(0, bar.getBoundingClientRect().bottom) : 0;

    var kept = [];
    document.querySelectorAll(LEDGES).forEach(function (element) {
      var rect = element.getBoundingClientRect();
      if (rect.width < 32 || !rect.height) return;

      var top = rect.top + scrollTop;
      var field = ledges.find(function (ledge) { return ledge.element === element; });
      var previousTop = field ? field.top : top;
      if (!field || Math.abs(field.span - rect.width) > 1) {
        var next = newField(rect.left, rect.width, false);
        next.element = element;
        next.caps.fill(Math.min(10, 4 + rect.width * 0.006));
        if (field) resample(field.cells, next);
        else dust(next);
        rehome(field, next);
        field = next;
      }

      field.left = rect.left;
      field.top = top;
      shiftResting(field, top - previousTop);
      kept.push(field);
    });

    balls.forEach(function (ball) {
      if (ball.field && !ball.field.fixed && kept.indexOf(ball.field) < 0) ball.field = null;
    });
    ledges = kept;
  }

  function shiftResting(field, delta) {
    if (!delta) return;
    balls.forEach(function (ball) {
      if (ball.field === field && !ball.below) ball.y += delta;
    });
  }

  function landed(x, previousY, y, area) {
    for (var i = 0; i < ledges.length; i++) {
      var ledge = ledges[i];
      if (!covers(ledge, x) || !visible(ledge)) continue;
      var top = surface(ledge, x);
      if (previousY <= top && y >= top) {
        deposit(ledge, x, area);
        return true;
      }
    }

    if (y >= surface(ground, x)) {
      deposit(ground, x, area);
      return true;
    }
    return false;
  }

  function updateSnow(dt) {
    clock += dt;
    var wind = 14 * Math.sin(clock * 0.13) + 7 * Math.sin(clock * 0.41 + 1);

    for (var i = 0; i < flakes.length; i++) {
      var flake = flakes[i];
      var previousY = flake.y;
      flake.y += flake.fall * dt;
      flake.x += (wind + 10 * Math.sin(clock * flake.sway + flake.phase)) * dt * flake.r * 0.5;
      if (flake.x < -4) flake.x += width + 8;
      else if (flake.x > width + 4) flake.x -= width + 8;

      if (landed(flake.x, previousY, flake.y, Math.PI * flake.r * flake.r)) flakes[i] = newFlake(false);
    }

    clumps = clumps.filter(function (clump) {
      var previousY = clump.y;
      clump.vy += GRAVITY * 0.5 * dt;
      clump.x += clump.vx * dt;
      clump.y += clump.vy * dt;
      return !landed(clump.x, previousY, clump.y, CLUMP_AREA) && clump.y < height;
    });
  }

  function chainLength(ball) {
    var size = 1;
    while (ball.above) { ball = ball.above; size++; }
    return size;
  }

  function stackSize(ball) {
    while (ball.below) ball = ball.below;
    return chainLength(ball);
  }

  function mass(ball) {
    var total = 0;
    for (; ball; ball = ball.above) total += ball.r * ball.r;
    return total;
  }

  function canStack(small, big) {
    return !big.above && !small.below && small.r < CLIMB_RATIO * big.r && stackSize(big) + chainLength(small) <= 3;
  }

  function stack(small, big) {
    small.below = big;
    big.above = small;
    small.ox = small.x - big.x;
    small.oy = small.y - big.y;
    small.field = null;
  }

  function unstack(ball) {
    ball.below.above = null;
    ball.below = null;
  }

  // Snow picked up from rest slows the ball, keeping its momentum.
  function grow(ball, area) {
    var r = Math.sqrt(ball.r * ball.r + area / Math.PI);
    ball.vx *= ball.r * ball.r / (r * r);
    ball.y -= r - ball.r;
    ball.r = r;
  }

  // Clears the snow under a rolling ball down to the surface beneath it. The ball grows by exactly that much
  // snow; once it is at full size it shoves the snow ahead of itself instead.
  function gather(ball, field) {
    var reach = Math.max(field.step, ball.r * 0.5);
    var first = Math.max(0, Math.ceil((ball.x - reach - field.left) / field.step));
    var last = Math.min(field.cells.length - 1, Math.floor((ball.x + reach - field.left) / field.step));
    var area = 0;
    for (var i = first; i <= last; i++) {
      area += field.cells[i] * field.step;
      field.cells[i] = 0;
    }
    if (!area) return;

    if (ball.r < maxRadius) grow(ball, area);
    else deposit(field, ball.x + Math.sign(ball.vx) * (reach + field.step), area);

    // The ball sinks into the track it just cleared instead of hovering over it.
    ball.y = surface(field, ball.x) - ball.r;
  }

  function integrate(ball, h) {
    ball.previousBottom = ball.y + ball.r;
    ball.vy += GRAVITY * h;
    ball.x += ball.vx * h;
    ball.y += ball.vy * h;

    if (ball.x < ball.r) {
      ball.x = ball.r;
      ball.vx = Math.abs(ball.vx) * 0.3;
    } else if (ball.x > width - ball.r) {
      ball.x = width - ball.r;
      ball.vx = -Math.abs(ball.vx) * 0.3;
    }
  }

  function push(ball, x, y, vx, vy) {
    var dx = ball.x - x;
    var dy = ball.y - y;
    var reach = ball.r + pointer.radius;
    var distanceSquared = dx * dx + dy * dy;
    if (distanceSquared >= reach * reach) return;

    pointer.pushed = true;
    ball.shoved = true;
    var distance = Math.sqrt(distanceSquared) || 0.001;
    var nx = dx / distance;
    var ny = dy / distance;
    var low = dy <= 0 && !ball.below;
    if (low) {
      // A pointer below a ball's middle meets it like a wall: it shoves the ball along, never slips under or flings it up.
      nx = Math.abs(dx) > 1 ? Math.sign(dx) : (vx < 0 ? -1 : 1);
      ny = 0;
    }
    // A pointer pressed into a blocked ball keeps pushing like a hand leaning on it, harder the deeper it presses.
    var depth = reach - (low ? Math.abs(dx) : distance);
    var speed = vx * nx + vy * ny + Math.max(0, depth) * PRESS;
    if (ball.below) {
      if (speed < KNOCK_SPEED) return;
      unstack(ball);
    }

    if (low) {
      ball.x = x + nx * reach;
    } else {
      ball.x = x + nx * reach;
      ball.y = y + ny * reach;
    }
    var along = ball.vx * nx + ball.vy * ny;
    if (along < speed) {
      ball.vx += (speed - along) * nx;
      ball.vy += (speed - along) * ny;
    }
  }

  // A ball much smaller than the one it touches cannot shove it; snow grips, so a push into the bigger ball's
  // side turns into a climb, and near the top the ball slows and stays if it can be stacked there.
  function climb(small, big, nx, ny, reach, h) {
    var vx = small.vx - big.vx;
    var vy = small.vy - big.vy;
    var into = vx * nx + vy * ny;
    var angle = Math.atan2(nx, -ny);
    // A pointer pressing a wedged ball sideways would drag it back down the flank; the climb keeps the height it reached.
    if (small.climb !== null && small.climb * angle > 0 && Math.abs(small.climb) < Math.abs(angle)) angle = small.climb;
    if (small.shoved && into < 0) {
      // A shove into the bigger ball rolls the smaller one up around it towards the top, past the overhang below its middle.
      var turn = Math.min(Math.abs(angle), Math.min(CLIMB_SPEED, -into) * h / reach);
      angle -= Math.sign(angle) * turn;
      vx = 0;
      vy = 0;
    } else if (into < 0) {
      vx -= into * nx;
      vy -= into * ny;
    }
    small.x = big.x + Math.sin(angle) * reach;
    small.y = big.y - Math.cos(angle) * reach;
    small.climb = angle;
    small.climbing = true;

    if (Math.abs(angle) < STICK_ANGLE && canStack(small, big)) {
      var damp = Math.exp(-10 * h);
      vx *= damp;
      vy *= damp;
      if (Math.hypot(vx, vy) < STICK_SPEED) {
        stack(small, big);
        return;
      }
    }

    small.vx = big.vx + vx;
    small.vy = big.vy + vy;
  }


  function collide(a, b, h) {
    if (a.below === b || b.below === a || (a.below && b.below)) return;
    var dx = a.x - b.x;
    var dy = a.y - b.y;
    var reach = a.r + b.r;
    var distanceSquared = dx * dx + dy * dy;
    if (distanceSquared >= (reach + 0.5) * (reach + 0.5)) return;

    var distance = Math.sqrt(distanceSquared) || 0.001;
    var nx = dx / distance;
    var ny = dy / distance;
    var small = a.r <= b.r ? a : b;
    var big = small === a ? b : a;
    var sign = small === a ? 1 : -1;

    if (small.below) {
      var free = big;
      big = small;
      small = free;
      sign = -sign;
    }
    if (big.below || small.r < CLIMB_RATIO * big.r) {
      if (small.r < CLIMB_RATIO * big.r) climb(small, big, nx * sign, ny * sign, reach, h);
      else separate(small, big, nx * sign, ny * sign, reach, 0);
      return;
    }

    if (distance >= reach) return;
    separate(a, b, nx, ny, reach, mass(a) / (mass(a) + mass(b)));
  }

  // Pushes a out of b along the normal, sharing the correction by mass, and stops them closing on each other.
  function separate(a, b, nx, ny, reach, share) {
    var overlap = reach - Math.hypot(a.x - b.x, a.y - b.y);
    if (overlap > 0) {
      a.x += nx * overlap * (1 - share);
      a.y += ny * overlap * (1 - share);
      b.x -= nx * overlap * share;
      b.y -= ny * overlap * share;
    }

    var closing = (a.vx - b.vx) * nx + (a.vy - b.vy) * ny;
    if (closing >= 0) return;
    a.vx -= closing * nx * (1 - share);
    a.vy -= closing * ny * (1 - share);
    b.vx += closing * nx * share;
    b.vy += closing * ny * share;
  }

  // Rests a ball on the highest snow surface it reached from above, then lets it roll with friction.
  function support(ball, h) {
    var best = ground;
    var bestTop = surface(ground, ball.x);
    ledges.forEach(function (ledge) {
      if (!covers(ledge, ball.x)) return;
      var top = surface(ledge, ball.x);
      if (top < bestTop && ball.y + ball.r >= top && ball.previousBottom <= top + 3) {
        best = ledge;
        bestTop = top;
      }
    });

    if (ball.y + ball.r < bestTop - 0.5) {
      ball.field = null;
      return;
    }

    ball.y = bestTop - ball.r;
    if (ball.vy > 0) ball.vy = 0;
    ball.field = best;

    var speed = Math.abs(ball.vx);
    var slow = (ROLL_DECEL + 1.5 * speed) * h;
    ball.vx = speed <= slow ? 0 : ball.vx - Math.sign(ball.vx) * slow;
    ball.angle += ball.vx * h / ball.r;
    if (ball.vx) gather(ball, best);
  }

  function placeStacks(h) {
    var ease = 1 - Math.exp(-12 * h);
    settling = false;
    balls.forEach(function (ball) {
      if (ball.below) return;
      for (var below = ball, above = ball.above; above; below = above, above = above.above) {
        var target = -(below.r + above.r) * STACK_GAP;
        above.ox -= above.ox * ease;
        above.oy += (target - above.oy) * ease;
        above.x = below.x + above.ox;
        above.y = below.y + above.oy;
        above.vx = below.vx;
        above.vy = below.vy;
        if (Math.abs(above.ox) > 0.2 || Math.abs(above.oy - target) > 0.2) settling = true;
      }
    });
  }

  function overlapsFreeBall(x, y, radius) {
    return balls.some(function (ball) {
      return !ball.below && Math.hypot(ball.x - x, ball.y - y) < ball.r + radius;
    });
  }

  // Starts a snowball in front of a pointer moving through snow, unless a ball is already close or the
  // gesture is already pushing one.
  function seed(x, y, vx) {
    if (!pointer.solid || pointer.pushed || Math.abs(vx) < 40 || balls.length >= MAX_BALLS) return;
    var field = snowAt(x, y, pointer.radius * 0.5, 2);
    if (!field) return;
    if (overlapsFreeBall(x, y, pointer.radius + SEED_RADIUS * 3)) return;

    var seedX = x + Math.sign(vx) * (pointer.radius + SEED_RADIUS + 1);
    if (!covers(field, seedX)) return;
    var needed = Math.PI * SEED_RADIUS * SEED_RADIUS;
    var taken = take(field, seedX, needed);
    if (taken < needed) {
      deposit(field, seedX, taken);
      return;
    }

    balls.push({
      x: seedX, y: surface(field, seedX) - SEED_RADIUS, r: SEED_RADIUS, vx: vx, vy: 0, angle: 0,
      field: field, shoved: false, climb: null, climbing: false, below: null, above: null, ox: 0, oy: 0, previousBottom: 0
    });
  }

  function physics(dt) {
    var h = dt / SUBSTEPS;
    var fromX = 0;
    var fromY = 0;
    if (pointer) {
      fromX = pointer.frameX;
      fromY = pointer.frameY;
      pointer.vx = pointer.vx * 0.3 + (pointer.x - fromX) / dt * 0.7;
      pointer.vy = pointer.vy * 0.3 + (pointer.y - fromY) / dt * 0.7;
      seed(pointer.x, pointer.y, pointer.vx);
    }

    for (var s = 1; s <= SUBSTEPS; s++) {
      balls.forEach(function (ball) {
        ball.shoved = false;
        ball.climbing = false;
        if (!ball.below) integrate(ball, h);
      });

      if (pointer) {
        var x = fromX + (pointer.x - fromX) * s / SUBSTEPS;
        var y = fromY + (pointer.y - fromY) * s / SUBSTEPS;
        if (!pointer.solid) pointer.solid = !overlapsFreeBall(x, y, pointer.radius);
        if (pointer.solid) balls.forEach(function (ball) { push(ball, x, y, pointer.vx, pointer.vy); });
      }

      for (var i = 0; i < balls.length; i++) {
        for (var j = i + 1; j < balls.length; j++) collide(balls[i], balls[j], h);
      }
      balls.forEach(function (ball) { if (!ball.climbing) ball.climb = null; });

      balls.forEach(function (ball) { if (!ball.below) support(ball, h); });
      placeStacks(h);
    }

    if (pointer) {
      pointer.frameX = pointer.x;
      pointer.frameY = pointer.y;
    }
  }

  function snowAt(x, y, above, depth) {
    for (var i = 0; i < ledges.length; i++) {
      var ledge = ledges[i];
      if (!covers(ledge, x) || !visible(ledge) || heightAt(ledge, x) < depth) continue;
      if (y >= surface(ledge, x) - above && y <= base(ledge) + 1) return ledge;
    }
    return heightAt(ground, x) >= depth && y >= surface(ground, x) - above ? ground : null;
  }

  function drawFlakes() {
    if (!flakes.length && !clumps.length) return;
    ctx.beginPath();
    flakes.concat(clumps).forEach(function (flake) {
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

  function drawField(field, fill) {
    var bottom = base(field);
    var cells = field.cells;
    ctx.beginPath();
    ctx.moveTo(field.left, bottom - cells[0]);
    for (var i = 1; i < cells.length; i++) ctx.lineTo(field.left + i * field.step, bottom - cells[i]);
    if (colors.snowEdge) {
      ctx.lineWidth = 1;
      ctx.strokeStyle = colors.snowEdge;
      ctx.stroke();
    }
    ctx.lineTo(field.left + field.span, bottom);
    ctx.lineTo(field.left, bottom);
    ctx.fillStyle = fill;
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
      var size = Math.max(0.8, ball.r * 0.05);
      dot(ball.x + Math.cos(angle) * distance, ball.y + Math.sin(angle) * distance, size);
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

    // Snow and balls stay under the sticky header.
    ctx.save();
    ctx.beginPath();
    ctx.rect(0, headerBottom, width, height - headerBottom);
    ctx.clip();

    ledges.forEach(function (ledge) {
      var y = base(ledge);
      if (y > headerBottom - 12 && y < height + 2) drawField(ledge, colors.snowTop);
    });

    if (!groundFill) {
      groundFill = ctx.createLinearGradient(0, height - 30, 0, height);
      groundFill.addColorStop(0, colors.snowTop);
      groundFill.addColorStop(1, colors.snowBottom);
    }
    drawField(ground, groundFill);

    balls.forEach(function (ball) {
      if (ball.below) return;
      var middle = ball.above;
      var head = middle && middle.above;
      if (head) drawArms(middle);
      for (var part = ball; part; part = part.above) drawBall(part);
      if (head) drawFace(head, middle);
    });
    ctx.restore();
  }

  function animating() {
    if (document.hidden) return false;
    if (flakes.length || clumps.length || pointer || settling) return true;
    return balls.some(function (ball) { return !ball.below && (!ball.field || ball.vx); });
  }

  function tick(now) {
    frame = 0;
    var dt = Math.min(0.05, Math.max(0.001, (now - lastTime) / 1000));
    lastTime = now;

    var scroll = window.scrollY;
    if (scroll !== scrollTop) {
      balls.forEach(function (ball) {
        if (!ball.below && ball.field && !ball.field.fixed) ball.y -= scroll - scrollTop;
      });
      scrollTop = scroll;
    }
    if (measureQueued) measure();

    updateSnow(dt);
    ledges.forEach(relax);
    relax(ground);
    physics(dt);
    draw();
    if (animating()) frame = requestAnimationFrame(tick);
  }

  function wake() {
    if (frame || document.hidden) return;
    lastTime = performance.now();
    frame = requestAnimationFrame(tick);
  }

  function pressable(x, y) {
    var nearBall = balls.some(function (ball) { return Math.hypot(ball.x - x, ball.y - y) < ball.r + BALL_REACH; });
    return nearBall || snowAt(x, y, 8, 1.5) !== null;
  }

  function onPointerDown(event) {
    if (pointer || event.button !== 0 || !event.isPrimary) return;
    var x = event.clientX;
    var y = event.clientY;
    if (!pressable(x, y)) return;

    event.preventDefault();
    var radius = event.pointerType === "touch" ? 16 : 10;
    pointer = {
      id: event.pointerId, x: x, y: y, frameX: x, frameY: y, vx: 0, vy: 0, radius: radius,
      solid: !overlapsFreeBall(x, y, radius), pushed: false, startX: x, startY: y
    };
    document.documentElement.style.cursor = "grabbing";
    wake();
  }

  function onPointerMove(event) {
    if (pointer) {
      if (event.pointerId !== pointer.id) return;
      pointer.x = event.clientX;
      pointer.y = event.clientY;
      wake();
      return;
    }

    if (event.pointerType === "mouse") {
      var cursor = pressable(event.clientX, event.clientY) ? "grab" : "";
      if (document.documentElement.style.cursor !== cursor) document.documentElement.style.cursor = cursor;
    }
  }

  function swallowClick(event) {
    event.preventDefault();
    event.stopPropagation();
  }

  function onPointerUp(event) {
    if (!pointer || event.pointerId !== pointer.id) return;
    if (Math.abs(event.clientX - pointer.startX) + Math.abs(event.clientY - pointer.startY) > 6) {
      addEventListener("click", swallowClick, true);
      setTimeout(function () { removeEventListener("click", swallowClick, true); }, 0);
    }

    pointer = null;
    document.documentElement.style.cursor = "";
    wake();
  }

  function remeasure() {
    measureQueued = true;
    wake();
  }

  function start() {
    pickColors();
    document.body.appendChild(canvas);
    resize();

    addEventListener("resize", resize);
    addEventListener("scroll", remeasure, { passive: true });
    new ResizeObserver(remeasure).observe(document.body);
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

    // Keeps a push through the snow from scrolling the page or selecting text.
    document.addEventListener("touchstart", function (event) { if (pointer) event.preventDefault(); }, { capture: true, passive: false });
    document.addEventListener("selectstart", function (event) { if (pointer) event.preventDefault(); }, true);
  }

  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start);
  else start();
})();
