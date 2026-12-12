// Counter fronts face -Y. Worktops sit at H, so the small props also fit
// counters, desks and service trolleys with different support structures.
export function service(s) {
  const { n, w, d, style, box, cyl, ball, rod, group, p } = s;
  const sides = [-1, 1], H = 1.35, halfTurn = Math.PI;
  const rough = style === "essential", heritage = style === "craftsman" || n === 5;
  const industrial = style === "endurance" || n === 6, diner = style === "hospitality";
  const luxe = style === "precision", rustic = style === "reclaimed";
  const edge = luxe ? "gold" : heritage ? "brass" : rustic ? "copper" : p.trim;
  const surface = luxe ? "marble" : heritage ? "walnut" : rough ? "plywood" : p.top;
  const shell = luxe ? "#0c5547" : n === 5 ? "walnut" : p.body;
  const ink = "#17252c", porcelain = "#fff9e7", sea = "#358c96", amber = "#efac36";

  function patch(x, y, z, size = .35, angle = 0) {
    group(x, y, z, angle, () => {
      for (const sign of sides)
        box(0, sign * .007, 0, size * 1.3, .02, size * .29, "tape", .004, 0, 0, sign * .74);
    });
  }

  function sprig(x, y, z, size) {
    cyl(x, y, z + size * .68, size * .8, size * 1.36, luxe ? "marble" : "#be603c", size);
    cyl(x, y, z + size * 1.34, size * 1.06, .055, edge);
    for (let i = 0; i < 6; i++) {
      const a = i * Math.PI / 3;
      ball(x + size * .6 * Math.cos(a), y + size * .6 * Math.sin(a), z + size * 2,
        size * .37, size * .34, size * (i % 2 ? 1.25 : .98), i % 2 ? "#649847" : "#27654a", a, 0, .7);
    }
    if (luxe || rustic) for (const sign of sides)
      ball(x + sign * .06, y, z + size * (sign > 0 ? 3.25 : 3), .06, .07, .07, sign > 0 ? "cream" : "red");
  }

  function counter() {
    const W = w - .12, D = d - (luxe ? .264 : heritage ? .14 : .12), x = W / 2 - .15, y = D / 2 - .14;
    // Sawhorses, packing crate and a visibly crooked apron on the starter.
    if (rough) {
      for (const i of sides) for (const j of sides) {
        box(i * x, j * y, .638, .16, .13, 1.26, i === j ? "pine" : "#935433", .012, i * .08, j * .045, -i * .095);
        box(i * (x + .04), j * y, .21, .19, .16, .1, "tape", .008, 0, 0, -i * .095);
      }
      for (const j of sides) {
        box(0, j * y, .28, W - .13, .13, .12, "oak");
        box(0, j * (y + .065), .95, W - .13, .09, .49, "#b58050", .012, 0, 0, j * .057);
        patch(-x * .57, j * (y + .115), .96, .38);
        for (const i of sides) ball(i * x, j * (y + .116), 1.05, .035, .026, .035, "iron");
      }
      box(0, 0, .34, W - .3, D - .18, .085, "plywood");
      box(-.12, 0, .57, .84, .54, .38, "#895a38", .015, .09);
      box(-.12, 0, .57, .18, .56, .39, "#d8bd82", .008, .09);
      for (let i = -1; i <= 1; i++)
        box(i * .021, i * D / 3, H - .074, W - .025 * i, D / 3 - .008, .148, ["oak", "plywood", "pine"][i + 1], .01);
      box(W * .34, 0, H + .003, .14, D - .03, .015, "tape", .004, -.1);
      return;
    }
    const radius = diner ? .175 : luxe ? .105 : .045;
    box(0, 0, .11, W - .25, D - .19, .22, p.dark, .055);
    box(0, 0, .7, W - .18, D - .18, 1.05, shell, radius);
    box(0, 0, .216, W - .12, D - .12, .075, edge);
    box(0, 0, H - .183, W - .065, D - .065, .09, edge);
    box(0, 0, H - .075, W, D, .15, surface, diner ? .07 : .04);
    for (const i of sides) for (const j of sides) {
      if (luxe || diner || heritage) {
        const r = diner ? .145 : heritage ? .074 : .082;
        cyl(i * x, j * y, .711, r, .93, diner ? p.accent : shell);
        for (const z of [.293, 1.101]) cyl(i * x, j * y, z, r + .014, .065, edge);
      } else {
        box(i * x, j * y, .706, .187, .185, .96, edge);
        if (industrial) for (const z of [.35, 1.04])
          ball(i * x, j * (y + .09), z, .044, .035, .044, "chrome");
      }
    }
    for (const face of sides) group(0, 0, 0, face > 0 ? halfTurn : 0, () => {
      const front = -y - .06, span = W - .56;
      if (luxe) {
        box(0, front, .7, span, .048, .765, edge);
        box(0, front - .024, .7, span - .07, .038, .696, "#073b38");
        for (let i = -5; i <= 5; i++) cyl(i * span / 12, front - .04, .697, .023, .664, "gold");
        box(0, front - .073, .7, .42, .08, .42, edge, .02, 0, 0, .785);
        box(0, front - .117, .7, .345, .05, .345, "marble", .018, 0, 0, .785);
        ball(0, front - .15, .7, .119, .054, .119, "#0f9472");
        box(0, front, 1.14, span, .066, .044, "glow");
      } else if (heritage) {
        for (const i of sides) {
          box(i * span / 4, front, .704, span * .475, .07, .785, "walnut");
          box(i * span / 4, front - .032, .704, span * .404, .04, .68, "brass");
          box(i * span / 4, front - .049, .704, span * .374, .042, .638, "#28514b");
          ball(i * .108, front - .099, .91, .049, .045, .049, "brass");
        }
      } else if (industrial) {
        box(0, front, .7, span, .075, .73, "iron");
        for (let i = -2; i <= 2; i++)
          box(0, front - .047, .68 + i * .105, span * .8, .055, .047, "#627078", .01);
        box(0, front - .045, 1.053, span, .045, .078, "#e57627");
      } else if (rustic) {
        const count = w === 3 ? 9 : 6;
        for (let i = 0; i < count; i++)
          box(((i + .5) / count - .5) * span, front, .691, span / count - .014, .067, .89,
            ["oak", "#bc875a", "pine", "#738d77"][i % 4], .01);
        box(0, front - .06, .695, Math.hypot(span, .744), .08, .115, "walnut", .012, 0, 0, Math.atan2(.744, span));
      } else {
        for (const z of [.46, .91]) {
          box(0, front, z, span, .084, .405, diner ? "cream" : p.accent, .04);
          box(0, front - .083, z + .052, span * .43, .096, .07, edge);
        }
      }
    });
  }

  function cup(x, y, z, color = porcelain, drink = "#63301e") {
    cyl(x, y, z + .117, .105, .234, color, .14);
    cyl(x, y, z + .232, .118, .014, drink);
    ball(x + .133, y, z + .13, .068, .033, .071, color);
  }

  function plates(x, y, z, count, radius, dirty = false) {
    for (let i = 0; i < count; i++) {
      const cx = x + (i % 2 && (dirty || rough) ? .035 : 0);
      cyl(cx, y, z + .033 + i * .063, radius * .8, .07, i % 2 ? "#e2eced" : porcelain, radius);
    }
    z += count * .063;
    cyl(x, y, z, radius * .82, .023, luxe ? edge : "#acbdbe");
    cyl(x, y, z + .01, radius * .753, .025, porcelain);
    if (dirty) for (const i of sides) ball(x + i * .082, y + i * .05, z + .03, .077, .044, .018, i < 0 ? "#ce6243" : "#789341");
  }

  function lamp(x, y, z, sign) {
    cyl(x, y, z + .029, .17, .058, edge, .14);
    rod(x, y, z, x + sign * .084, y, z + .44, .038, edge);
    rod(x + sign * .084, y, z + .44, x - sign * .115, y, z + .635, .033, edge);
    ball(x + sign * .084, y, z + .44, .065, .065, .065, p.dark);
    const a = x - sign * .115;
    if (heritage || luxe) {
      box(a, y, z + .6, .52, .272, .172, "#12614a", .072);
      box(a, y, z + .513, .47, .24, .045, "glow");
    } else {
      cyl(a, y, z + .546, .18, .188, rough ? "red" : p.accent, .089);
      cyl(a, y, z + .451, .151, .037, "glow");
    }
  }

  function ledger(x, y, z, scale = 1) {
    group(x, y, z, rough ? .16 : -.07, () => {
      box(0, 0, .027, .874 * scale, .584 * scale, .054, heritage ? "walnut" : "#863932", .019);
      for (const i of sides) {
        box(i * .209 * scale, 0, .073, .395 * scale, .533 * scale, .079, "#fff1cb", .015);
        for (let j = -1; j <= 2; j++)
          box(i * .207 * scale, .086 * j * scale, .114, .278 * scale, .016, .008, "#bca491", .002);
      }
      box(.022, -.087 * scale, .116, .045, .482 * scale, .012, "red", .003);
      rod(.21 * scale, -.233 * scale, .14, .412 * scale, .154 * scale, .14, .023, ink);
      rod(.412 * scale, .154 * scale, .14, .44 * scale, .208 * scale, .14, .023, "gold");
    });
  }

  function host() {
    counter();
    const y = n === 22 ? -.406 : -.026;
    box(0, d / 2 - .16, H + .094, w - .24, .124, .194, shell);
    box(0, d / 2 - .16, H + .19, w - .219, .137, .042, edge);
    ledger(-.037, y, H);
    const x = .639, metal = rough ? "steel" : "gold";
    cyl(x, y, H + .048, .189, .096, p.dark);
    ball(x, y, H + .11, .17, .17, .149, metal);
    cyl(x, y, H + .257, .028, .102, edge);
    cyl(x, y, H + .309, .067, .044, metal);
    if (n === 5) sprig(-.665, .027, H, .128);
    else if (luxe || heritage) lamp(-.71, .155, H, -1);
    else if (rustic || diner) sprig(-.67, .061, H, .139);
    else {
      cyl(-.657, y, H + .137, .122, .274, p.accent, .137);
      for (let i = -1; i <= 1; i++)
        rod(-.657, y, H + .13, -.657 + i * .114, y + .033, H + .456 - .049 * i, .028, ["red", ink, amber][i + 1]);
    }
    if (n === 22) {
      screen(.13, .373, H, .95, true);
      sprig(-.608, .459, H, .15);
    }
    // The night service podium carries an overhead library light.
    if (s.second) {
      for (const i of sides) {
        const a = i * .783, b = d / 2 - .16;
        cyl(a, b, H + .586, .041, .913, edge);
        rod(a, b, H + 1.025, a, b - .251, H + 1.13, .041, edge);
      }
      box(0, d / 2 - .41, H + 1.13, 1.696, .219, .16, shell, .052);
      box(0, d / 2 - .41, H + 1.057, 1.581, .166, .069, "glow");
    }
  }

  function screen(x, y, z, width, keys = false) {
    const height = width * .631, center = z + height / 2 + .226;
    const depth = rough ? .3 : .116;
    box(x, y, z + .042, width * .57, .324, .084, p.dark);
    box(x, y, z + .216, .14, .101, .365, edge);
    box(x, y, center, width, depth, height, rough ? "#9d9675" : luxe ? "gold" : p.dark, .045);
    const front = y - depth / 2;
    box(x, front, center, width * .907, .024, height * .84, ink, .009);
    box(x, front - .017, center + height * .31, width * .838, .021, height * .117, "led", .005);
    if (keys) {
      for (let row = 0; row < 2; row++) for (let i = -1; i <= 1; i++)
        box(x + i * width * .28, front - .023, center + height * (.059 - .27 * row), width * .24, .024,
          height * .203, [sea, "#74bdbb", "#ee9855", "#40978a", "#ede9be", "#db5f44"][row * 3 + i + 1], .006);
    } else {
      for (let i = 0; i < 6; i++) {
        const h = height * [.21, .38, .304, .514, .294, .459][i];
        box(x + (i - 2.5) * width * .134, front - .021, center - height * .334 + h / 2, width * .093, .025, h, i === 3 ? amber : "#50c4aa", .005);
      }
    }
    if (rough) {
      patch(x + width * .17, y + depth / 2, center, width * .364);
      box(x - width * .36, y, center + height / 2 - .026, .118, depth + .036, .086, "tape", .014, 0, 0, .161);
    } else {
      box(x, y + depth / 2, center, width * .315, .031, height * .268, p.accent, .014);
      box(x, y + depth / 2 + .016, center, width * .21, .024, .036, "led", .009);
    }
  }

  function cashier() {
    counter();
    const solo = n === 24;
    const x = solo ? 0 : -.183;
    box(x, 0, H + .124, solo ? .774 : 1.238, .74, .248, p.dark);
    box(x, -.374, H + .124, solo ? .717 : 1.16, .045, .161, edge);
    ball(x, -.406, H + .124, .047, .025, .047, "iron");
    screen(x, .12, H + .248, solo ? .823 : luxe ? 1.22 : 1.014, true);
    box(x, -.197, H + .29, .629, .241, .084, "iron");
    for (let i = -2; i <= 2; i++) for (const j of sides)
      box(x + i * .118, -.197 + j * .054, H + .343, .097, .079, .035, i === 2 ? "#ce5937" : "steel", .009);
    if (s.second) {
      // Separate pole display for the paying guest on the other side.
      const pole = solo ? .269 : -.68;
      cyl(pole, .354, H + .789, .039, 1.277, edge);
      box(pole, .354, H + 1.409, .444, .143, .244, p.dark, .041);
      box(pole, .426, H + 1.409, .381, .037, .163, "glass");
      for (let i = -1; i <= 1; i++) box(pole + i * .099, .451, H + 1.412, .081, .018, .084, "led");
    }
    if (solo) return;
    box(.659, .116, H + .176, .396, .456, .352, p.metal);
    box(.659, .115, H + .348, .334, .117, .04, "iron");
    box(.659, .167, H + .449, .259, .026, .218, "white", .006, 0, -.474);
    box(.659, .213, H + .546, .259, .148, .027, "white", .006);
    box(.67, -.247, H + .109, .319, .236, .218, p.dark);
    box(.67, -.247, H + .222, .247, .126, .022, "led", .006);
  }

  function cutlery(x, y, z) {
    box(x, y, z + .061, .56, .662, .122, edge);
    for (let i = -1; i <= 1; i++) {
      const a = x + i * .17;
      box(a, y, z + .117, .145, .603, .044, "#34454c", .014);
      for (const j of sides) {
        rod(a + j * .024, y - .225, z + .14, a + j * .016, y + .121, z + .15, .018, "steel");
        if (i === -1) ball(a + j * .024, y + .162, z + .151, .042, .084, .026, "chrome");
        else box(a + j * .023, y + .157, z + .148, .04, .147, .042, "chrome", .009);
      }
    }
  }

  function server() {
    counter();
    const a = w / 2 - .275;
    // The prep rack leaves the front of the worktop open.
    for (const i of sides) {
      box(i * a, .484, H + .328, .097, .656, .656, shell);
      if (rough) patch(i * a, .151, H + .38, .183);
    }
    box(0, .797, H + .319, 2 * a, .074, .638, p.dark);
    box(0, .464, H + .672, 2 * a + .19, .727, .112, surface);
    box(0, .115, H + .643, 2 * a + .19, .048, .088, edge);
    for (const i of sides) plates(i * (a - .369), .468, H, i < 0 ? 6 : 4, .281);
    if (w === 3) {
      for (let i = 0; i < 5; i++)
        box(0, .456, H + .048 + .088 * i, .723, .485, .097, i % 2 ? "cream" : p.cloth, .032, rough ? .07 * i : 0);
      ledger(.908, -.479, H, .915);
      if (n === 23) screen(.494, .458, H + .728, 1.03);
      else sprig(a - .148, .462, H + .728, .145);
    }
    for (let i = 0; i < (w === 3 ? 4 : 2); i++) {
      const x = -a + .148 + .363 * i;
      cup(x, .435, H + .728, i % 2 ? p.accent : "cream", "#dad9bf");
    }
    cutlery(-a + .196, -.422, H);
    plates(w === 3 ? -.155 : .355, -.403, H, 5, .34);
    if (luxe) box(0, .14, H + .58, a * 1.948, .057, .06, "glow");
    if (s.second) {
      // A raised rear rail for clipped order slips.
      for (const i of sides) cyl(i * a, .791, H + 1.06, .042, .873, edge);
      box(0, .791, H + 1.488, 2 * a + .121, .092, .109, edge);
      for (let i = -2; i <= 2; i++) {
        const x = i * a * .362;
        box(x, .735, H + 1.339, .205, .025, .33, i === 1 ? amber : "cream", .008, 0, 0, i * .056);
        box(x, .731, H + 1.477, .082, .058, .074, p.dark);
      }
    }
  }

  function dispenser(x, y, z, color, r, height) {
    const base = z + .366, rim = base + height;
    cyl(x, y, z + .05, r * 1.093, .1, edge);
    cyl(x, y, z + .2, r * .574, .28, shell, r * .903);
    cyl(x, y, base, r * 1.036, .091, edge);
    cyl(x, y, base + height / 2, r, height, color, r * .941);
    if (heritage || rustic) for (const dz of [.151, height - .121])
      cyl(x, y, base + dz, r + .022, .044, edge);
    for (const sign of sides)
      rod(x + r * .517 * sign, y - r * .864, base + .127,
        x + r * .481 * sign, y - r * .805, rim - .094, .015, "#fff3cd");
    cyl(x, y, rim, r, .103, edge, r * .77);
    ball(x, y, rim + .064, .065, .065, .057, edge);
    const tap = y - r - .137;
    rod(x, y - r + .038, base + .132, x, tap, base + .132, .042, p.metal);
    rod(x, tap, base, x, tap, base + .222, .037, p.metal);
    box(x, tap, base + .231, .164, .063, .061, p.dark);
    if (rough) patch(x, y + r - .006, base + height / 2, r * 1.19);
  }

  function drinks() {
    counter();
    const water = n === 44;
    const width = water ? 1.6 : 2.56;
    box(0, -.243, H + .039, width, .651, .078, "steel");
    box(0, -.243, H + .081, width - .095, .555, .026, "iron");
    for (let i = -7; i <= 7; i++) box(i * (width - .217) / 14, -.243, H + .094, .049, .531, .021, "chrome", .009);
    if (water) {
      box(0, .477, H + .53, 1.262, .684, 1.06, p.metal, .066);
      box(0, .134, H + .703, 1.24, .063, .515, p.dark);
      box(0, .106, H + .86, 1.099, .035, .076, "led");
      for (const i of sides) {
        rod(i * .261, .16, H + .596, i * .261, -.143, H + .596, .061, "chrome");
        cyl(i * .261, -.142, H + .575, .064, .151, i > 0 ? "red" : "#3287c3");
      }
      cyl(0, .477, H + 1.105, .316, .133, p.dark);
      cyl(0, .477, H + 1.228, .192, .192, "#5faac8", .364);
      cyl(0, .477, H + 1.569, .364, .502, "#5faac8");
      for (const h of [1.373, 1.703, 1.806]) cyl(0, .477, H + h, .378, .049, "#9adbdc");
      cup(-.267, -.187, H + .109);
    } else {
      for (let i = -1; i <= 1; i++) {
        const height = i === 0 && (luxe || rustic) ? .986 : industrial ? .884 : rough ? .58 : .744;
        dispenser(i * .853, .375, H, ["#edaa29", "#b23943", "#6cbd81"][i + 1], .346, height);
      }
      if (luxe || diner || industrial) {
        for (const i of sides) cyl(i * 1.266, .635, H + .809, .059, 1.618, edge);
        box(0, .493, H + 1.662, 2.772, .683, .175, shell, .069);
        box(0, .146, H + 1.632, 2.633, .023, .063, luxe ? "glow" : p.accent, .008);
      }
    }
    for (let i = 0; i < 3; i++) for (let k = 0; k <= i + 1; k++)
      cyl(width / 2 - .154 - .318 * i, -.746, H + .124 + .071 * k, .093, .248, "cream", .138);
    if (s.second) {
      // Front-mounted cup tower and a vertical sleeve of straws.
      const x = -width / 2 + .182;
      cyl(x, -.671, H + .318, .176, .636, shell);
      for (const z of [.086, .56]) cyl(x, -.671, H + z, .182, .058, edge);
      for (let j = 0; j < 5; j++) cyl(x, -.671, H + .615 + j * .063, .11, .124, "cream", .147);
      cyl(x + .313, -.673, H + .159, .105, .318, p.accent);
      for (let i = -1; i <= 1; i++)
        rod(x + .313, -.673, H + .131, x + .313 + i * .079, -.704, H + .656 + i * .053, .021, i ? "red" : "cream");
    }
  }

  function espresso() {
    counter();
    box(0, .148, H + .45, 1.524, .507, .9, "red", .091);
    box(0, -.208, H + .068, 1.578, .437, .136, "steel");
    box(0, -.203, H + .136, 1.369, .371, .033, "iron", .014);
    for (let i = -6; i <= 6; i++) box(i * .102, -.208, H + .156, .029, .33, .021, "chrome", .008);
    box(0, .005, H + .866, 1.697, .786, .362, "red", .107);
    box(0, -.371, H + .819, 1.493, .056, .186, "chrome");
    for (const i of sides) {
      cyl(i * .342, -.196, H + .613, .122, .157, "steel");
      rod(i * .342, -.196, H + .617, i * .584, -.39, H + .617, .042, "iron");
      cup(i * .342, -.241, H + .17);
      ball(i * .633, -.407, H + .816, .059, .034, .06, ink);
      cyl(i * .339, -.408, H + .816, .061, .025, "led", .061, 0, halfTurn / 2);
      for (let j = 0; j < 4; j++) box(i * .398, .404, H + .232 + j * .111, .367, .052, .049, "iron");
      if (!s.second) cup(i * .38, .082, H + 1.049, "cream", "#dbd1be");
    }
    rod(.761, -.026, H + .697, .848, -.254, H + .292, .029, "chrome");
    if (s.second) {
      // Dual bean hoppers distinguish the grinder-equipped machine.
      for (const i of sides) {
        const x = i * .348;
        cyl(x, .067, H + 1.118, .111, .155, edge);
        cyl(x, .067, H + 1.331, .126, .303, "walnut", .219);
        cyl(x, .067, H + 1.491, .236, .058, "chrome");
        ball(x, .067, H + 1.546, .071, .071, .048, p.dark);
      }
    }
  }

  function bus() {
    const h = rough ? 1.018 : 1.178;
    for (const i of sides) for (const j of sides) {
      cyl(i * .771, j * .674, .117, .117, .095, "iron", .117, 0, 0, halfTurn / 2);
      rod(i * .771, j * .674, .148, i * .771, j * .674, h + .29, .067, edge);
      if (industrial || luxe) cyl(i * .771, j * .674, h - .168, .086, .092, p.accent);
    }
    for (const z of [.306, h]) {
      box(0, 0, z - .066, 1.751, 1.542, .132, surface);
      for (const j of sides) box(0, j * .731, z + .013, 1.761, .088, .157, edge);
    }
    for (const i of sides) {
      rod(i * .771, .674, h + .275, i * .771, .869, h + .582, .054, edge);
      box(i * .818, 0, .572, .08, 1.369, .439, shell);
      if (rough) patch(i * .865, 0, .572, .36, i * halfTurn / 2);
      else for (let j = -1; j <= 1; j++) box(i * .868, j * .372, .572, .06, .105, .383, edge);
    }
    rod(-.771, .869, h + .582, .771, .869, h + .582, .053, edge);
    rod(-.581, .869, h + .582, .581, .869, h + .582, .072, p.dark);
    if (s.second) {
      // A removable towel bar and folded cloths visible on the push side.
      for (const i of sides) cyl(i * .771, .869, h + .816, .044, .531, edge);
      rod(-.771, .869, h + 1.073, .771, .869, h + 1.073, .043, edge);
      for (const i of sides) {
        box(i * .346, .859, h + 1.09, .525, .181, .079, p.cloth, .032);
        box(i * .346, .921, h + .805, .525, .075, .61, p.cloth);
        box(i * .346, .958, h + .586, .52, .025, .056, "cream");
      }
    }
    plates(-.367, .049, .306, 6, .321);
    for (let i = 0; i < 3; i++) box(.387, 0, .391 + .159 * i, .59, 1.099, .169, i % 2 ? p.cloth : "cream", .046);
    // Four raised sides leave the dishes visible inside the tub.
    box(-.209, 0, h + .051, 1.195, 1.246, .102, p.dark);
    for (const i of sides) {
      box(-.209, i * .585, h + .203, 1.197, .091, .407, shell);
      box(-.209 + i * .551, 0, h + .203, .091, 1.191, .407, shell);
      box(-.209, i * .585, h + .405, 1.222, .122, .066, edge);
    }
    plates(-.271, -.142, h + .103, 6, .357, true);
    for (const i of sides) cup(-.23 + .235 * i, .321, h + .103, "#92b9be", "#765438");
    for (let j = -1; j <= 1; j++) {
      const y = j * .421;
      cyl(.593, y, h + .198, .142, .396, p.accent, .167);
      cyl(.593, y, h + .398, .134, .02, p.dark);
      for (let k = -1; k <= 1; k++) {
        const x = .593 + k * .128;
        rod(.593, y, h + .297, x, y + .048, h + .628 - k * .049, .025, "steel");
        ball(x, y + .048, h + .648 - k * .049, .056, .024, .092, "chrome");
      }
    }
  }

  function desk() {
    const h = 1.134, live = n === 46;
    box(0, .252, h - .064, 2.848, 1.348, .128, surface, .06);
    box(0, .252, h - .159, 2.741, 1.249, .08, edge);
    box(0, .786, .596, 2.606, .12, .808, shell);
    for (const i of sides) {
      const x = 1.007 * i;
      if (i === -1 && (industrial || rough || rustic)) {
        for (const j of sides) {
          rod(x, .25 + j * .473, .08, x, .25 + j * .414, .99, .08, edge);
          rod(x, .25 + j * .438, .159, x, .25 - j * .412, .94, .038, edge);
        }
        box(x, .25, .052, .312, 1.104, .104, p.dark);
      } else {
        box(x, .251, .49, .643, 1.132, .98, shell, diner ? .105 : .04);
        for (let j = 0; j < 3; j++) {
          const z = .223 + .276 * j;
          box(x, -.328, z, .591, .069, .249, j === 0 ? p.accent : shell, .026, 0, 0, rough ? (j - 1) * .071 : 0);
          box(x, -.378, z, .258, .078, .056, edge);
        }
      }
      if (rough) patch(i * .989, .852, .591, .499);
      else for (let j = 0; j < (luxe ? 7 : 3); j++)
        box(i * (.238 + j * (luxe ? .156 : .345)), .858, .592, .059, .059, .688, edge);
    }
    // Seat and caster base, pushed in under the desk.
    s.mark(s.anchor("desk",0,-.526));
    cyl(0, -.526, .358, .086, .57, p.metal);
    for (let i = 0; i < 5; i++) {
      const x = .38 * Math.cos(i * 1.257), y = -.526 + .38 * Math.sin(i * 1.257);
      rod(0, -.526, .167, x, y, .091, .053, edge);
      ball(x, y, .071, .071, .068, .071, p.dark);
    }
    box(0, -.515, .636, .827, .703, .157, p.cloth, .074);
    for (const i of sides) box(i * .234, -.803, .892, .095, .083, .561, p.dark);
    box(0, -.858, 1.209, .833, .156, .641, p.cloth, .075, 0, -.087);
    if (rough) patch(.095, -.933, 1.189, .396);
    else for (const i of sides) box(i * .314, -.936, 1.203, .035, .029, .455, edge, .01);
    s.mark("");
    box(0, -.011, h + .019, 1.529, .636, .038, p.dark);
    if (live) {
      for (const i of sides) group(i * .586, .601, h, -i * .154, () => screen(0, 0, 0, 1.115));
    } else {
      screen(0, .554, h, luxe ? 1.429 : 1.121);
      lamp(-1.093, .578, h, -1);
      sprig(1.083, .581, h, .154);
    }
    box(0, -.048, h + .065, .949, .321, .064, p.metal);
    for (let i = -1; i <= 1; i++) for (let j = -2; j <= 2; j++)
      box(j * .172, -.048 + i * .092, h + .106, .157, .066, .029, ink, .008);
    ball(.614, -.033, h + .089, .084, .139, .063, edge);
    for (let i = 0; i < 4; i++)
      box(1.078, -.007, h + .02 + .037 * i, .493, .608, .04, i % 2 ? porcelain : p.accent, .012, .069 * i);
    cup(-1.05, -.056, h, p.accent);
    if (s.second) {
      // A raised document sorter and wraparound arms on the desk chair.
      box(1.087, -.018, h + .217, .618, .689, .064, edge);
      for (const i of sides) {
        box(1.087 + i * .298, -.018, h + .209, .052, .683, .418, shell);
        s.mark("Chair01");
        box(i * .414, -.556, .754, .076, .075, .382, edge);
        box(i * .414, -.609, .964, .136, .548, .103, p.cloth);
        s.mark("");
      }
      for (let j = 0; j < 3; j++) box(1.087, .141 + .074 * j, h + .472, .462, .061, .473, j ? "cream" : p.accent, .012, 0, -.145);
    }
  }

  function board() {
    const height = 1.373;
    for (const i of sides) {
      const x = i * .819;
      box(x, 0, .074, .225, .883, .148, edge);
      if (industrial || diner) for (const j of sides)
        ball(x, j * .316, .072, .103, .102, .072, "iron");
      cyl(x, 0, 1.039, .057, 2.048, edge);
      if (heritage || luxe) ball(x, 0, 2.139, .084, .084, .108, "gold");
    }
    box(0, 0, height, 1.857, .159, 1.398, shell, diner ? .078 : .039);
    if (s.second) {
      // Clock pediment with hands readable in both directions.
      box(0, 0, 2.132, 1.32, .211, .187, edge);
      rod(0, -.114, 2.264, 0, .114, 2.264, .263, p.dark);
      for (const i of sides) {
        rod(0, .111 * i, 2.264, 0, .142 * i, 2.264, .222, "cream");
        rod(0, .15 * i, 2.264, -.129 * i, .15 * i, 2.365, .018, p.dark);
        rod(0, .15 * i, 2.264, .06 * i, .15 * i, 2.343, .02, "red");
      }
    }
    for (const sign of sides) group(0, 0, 0, sign > 0 ? halfTurn : 0, () => {
      box(0, -.088, height, 1.711, .033, 1.241, edge, .014);
      box(0, -.113, height, 1.64, .024, 1.171, rough ? "#bd9258" : luxe ? "#124339" : "#eeeede", .009);
      for (let i = -2; i <= 3; i++) box((i - .5) * .228, -.131, height, .013, .016, 1.112, edge, .004);
      for (let j = -1; j <= 2; j++) box(0, -.135, height + j * .226 - .11, 1.593, .015, .018, edge, .004);
      for (let i = -3; i <= 3; i++) {
        const x = i * .228;
        box(x, -.156, height + .454, .173, .038, .116, p.accent);
        for (let k = 0; k < 2; k++) {
          const j = (i * 3 + k * 2 + 13 + sign) % 4;
          box(x, -.154, height + .223 - .226 * j, .184, .023, .13,
            ["#e06b51", "#508fbd", amber, "#64b49c"][(i + 4 + k) % 4], .009, 0, 0, rough ? -.136 * sign : 0);
        }
      }
      box(0, -.193, .718, 1.454, .245, .075, surface);
      rod(-.503, -.203, .786, -.013, -.203, .786, .032, "red");
      box(.383, -.2, .812, .279, .13, .113, p.dark);
      if (rough) patch(.781 * sign, -.186, 1.963, .292);
      if (luxe) box(0, -.116, 2.032, 1.604, .075, .062, "glow");
    });
  }

  function cart() {
    box(0, 0, .625, 1.617, .671, .674, "walnut");
    box(0, 0, .998, 1.872, .852, .13, "oak");
    for (const i of sides) {
      cyl(i * .716, .118, 1.482, .042, 1.35, "brass");
      for (let j = -4; j <= 4; j++)
        box(j * .166, i * .346, .632, .153, .034, .539, j % 2 ? "pine" : "oak", .012);
      for (const j of sides) {
        const x = j * .562, y = i * .383;
        cyl(x, y, .31, .31, .099, "iron", .31, 0, halfTurn / 2);
        cyl(x, y + i * .049, .31, .261, .031, "red", .261, 0, halfTurn / 2);
        for (let k = 0; k < 4; k++)
          box(x, y + i * .063, .31, .519, .03, .036, "cream", .012, 0, 0, k * .7854);
        ball(x, y + i * .078, .31, .078, .035, .078, "brass");
      }
    }
    dispenser(-.331, .081, 1.063, "#ffd34c", .229, .426);
    box(.396, -.08, 1.145, .593, .416, .163, "pine");
    for (let i = -1; i <= 1; i++) for (const j of sides)
      ball(.397 + i * .173, -.08 + j * .093, 1.26, .093, .102, .087, i + j ? "#ffdc38" : "#b7cf34");
    for (let i = -4; i <= 4; i++) for (const j of sides) {
      const cloth = i % 2 ? "cream" : "red";
      box(i * .21, j * .226, 2.119, .213, .494, .078, cloth, .018, 0, -j * .348);
      ball(i * .21, j * .451, 1.978, .106, .039, .113, cloth);
    }
    if (s.second) {
      // A sculpted lemon on the canopy ridge.
      ball(0, 0, 2.413, .321, .214, .196, "#fcda46", 0, 0, -.146);
      rod(.208, 0, 2.531, .286, 0, 2.723, .023, "walnut");
      ball(.393, 0, 2.678, .178, .089, .048, "#599b39", 0, 0, -.237);
    }
  }

  if (n === 5 || n === 22 || (n >= 77 && n <= 82)) host();
  else if (n === 6 || n === 23 || (n >= 83 && n <= 88)) server();
  else if (n === 7) espresso();
  else if (n === 44 || (n >= 89 && n <= 94)) drinks();
  else if (n === 24 || (n >= 95 && n <= 100)) cashier();
  else if (n >= 101 && n <= 106) bus();
  else if (n === 45 || n === 46 || (n >= 215 && n <= 220)) desk();
  else if (n >= 221 && n <= 226) board();
  else if (n === 228) cart();
  else throw new Error("Unknown service model " + n);
}
