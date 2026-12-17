// One authored model per catalogue entry. +Y is the utility side of a station.
// Units are floor tiles. All details (including patches and controls) are solid.
export function kitchen(s) {
  const { n, w, d, style, box, cyl, ball, rod, group, p } = s;
  const alt = s.second === true;
  const cheap = style === "essential", heritage = style === "craftsman";
  const heavy = style === "endurance", retro = style === "hospitality";
  const luxe = style === "precision", wood = style === "reclaimed";
  const core = style === "core", pro = style === "premium";
  const { body, top, trim, accent, dark, cloth, metal } = p;
  const X = w / 2 - .14, Y = d / 2 - .14, H = 1.35;
  const sides = [-1, 1], pi = Math.PI;
  const lip = luxe ? "gold" : heritage ? "copper" : retro ? "chrome" : metal;
  const casing = core ? "steel" : body;
  const worktop = luxe ? "marble" : core || heavy || pro ? "steel" : top;
  const rounding = retro ? .13 : luxe ? .07 : .035;
  const lights = luxe || pro ? "led" : "glow";
  const line = (count, span, draw) => {
    for (let i = 0; i < count; i++) draw(span * ((i + .5) / count - .5), i);
  };
  const dot = (x, y, z, r, c, depth = .05) => rod(x, y, z, x, y - depth, z, r, c);
  const grate = (x, y, z, width, count, color) => {
    line(count, width, dx => box(x + dx, y, z, width * .5 / count, .15, .014, color, .006));
  };

  // Visible from both the floor and the rear. The budget units have one lost
  // foot, replaced by two real bricks and a shim. The brass units sit on urn feet.
  function feet(casters = false) {
    for (const a of sides) for (const b of sides) {
      const x = (X - .11) * a, y = (Y - .11) * b;
      if (cheap && a === -1 && b === -1) {
        box(x, y, .048, .34, .23, .096, "#b85634", .018, .17);
        box(x + .02, y + .03, .14, .31, .2, .09, "#d18152", .017, -.22);
        box(x, y, .205, .26, .17, .04, "plywood", .009, .15);
      } else if (casters || heavy) {
        rod(x - .058, y, .105, x + .058, y, .105, .105, "black");
        rod(x - .065, y, .105, x + .065, y, .105, .059, lip);
        box(x, y, .184, .15, .115, .117, trim);
      } else if (luxe || heritage) {
        cyl(x, y, .03, .108, .06, trim, .086);
        ball(x, y, .117, .108, .108, .09, lip);
        cyl(x, y, .187, .081, .084, trim, .121);
      } else {
        cyl(x, y, .036, .091, .072, "black");
        cyl(x, y, .139, .063, .18, cheap ? "copper" : trim, .081);
      }
    }
  }

  function patch(x, y, z, scale = 1) {
    box(x, y, z, .46 * scale, .023, .37 * scale, "#ab593a", .008, 0, 0, .15);
    for (const a of sides) {
      box(x, y + Math.sign(y) * (.024 + .004 * a), z + a * .012, .6 * scale, .017,
        .114 * scale, "tape", .005, 0, 0, a * .73);
    }
  }

  function casingDetails(lo, hi) {
    const z = (lo + hi) / 2, h = hi - lo;
    if (cheap) {
      patch(-X * .53, Y + .01, z, Math.min(h * 1.3, 1.35));
      for (const a of sides) {
        box(a * (X + .005), 0, z, .026, Y * 1.16, h * .58, "#896b53", .01, 0, .06);
        box(a * (X + .021), 0, z, .02, Y * 1.04, h * .53, "#9eab93", .008, 0, -.04);
        for (const b of sides) {
          box(a * (X + .04), b * Y * .36, z + b * h * .18, .025, .11,
            Math.min(h * .65, .35), "tape", .008, 0, .33 * b);
        }
      }
      rod(.12, Y + .042, hi - .07, X * .41, Y + .042, lo + .075, .034, "copper");
      rod(X * .41, Y + .042, lo + .075, X - .13, Y + .042, z, .034, "copper");
    } else if (wood) {
      const planks = Math.max(2, Math.round(h / .23));
      line(planks, h * .94, (dz, i) => {
        const stain = ["oak", "pine", "#b67c4a", "oak"][i % 4];
        for (const a of sides) box(a * X, 0, z + dz, .045, 2 * Y - .1, h * .88 / planks, stain, .012);
        box(0, Y, z + dz, X * 2 - .1, .045, h * .88 / planks, stain, .012);
      });
      for (const a of sides) for (const b of sides) {
        box(a * (X - .04), b * (Y - .04), z, .145, .145, h, trim);
      }
    } else if (luxe || heritage || retro) {
      for (const a of sides) {
        box(a * X, 0, z, .044, Y * 1.8, h * .87, lip, .018);
        box(a * (X + .017), 0, z, .042, Y * 1.64, h * .75, casing, .017);
        if (luxe) {
          line(6, Y * 1.42, dy => cyl(a * (X + .042), dy, z, .027, h * .62, "gold"));
        } else {
          ball(a * (X + .04), 0, z, .023, .185, Math.min(h / 4, .14), accent);
        }
      }
      for (const a of sides) box(0, Y, z + a * h * .41, 2 * X - .1, .052, .048, lip);
      if (luxe) box(0, Y + .018, z, .25, .058, .25, trim, .02, 0, 0, pi / 4);
    } else if (heavy || pro) {
      for (const a of sides) for (const b of sides) {
        box(a * (X - .05), b * (Y - .05), z, .167, .167, h, trim);
        box(a * (X - .05), b * (Y - .05), hi - .096, .18, .18, .089, accent);
      }
    }
    if (!cheap && !wood) {
      for (const a of sides) {
        box(a * X * .54, Y, z, X * .53, .036, h * .5, dark);
        line(4, h * .42, dz => box(a * X * .54, Y + .023, z + dz, X * .48, .028, h * .051, metal, .009));
      }
    }
  }

  function deck(h) {
    box(0, 0, h - .145, 2 * X + .05, 2 * Y + .05, .06, trim);
    box(0, 0, h - .064, 2 * X + .14, 2 * Y + .14, .13, worktop, retro ? .062 : .035);
    if (luxe) box(0, 0, h - .126, 2 * X + .11, 2 * Y + .11, .025, "glow", .01);
  }

  function handle(x, y, z, width, color = lip) {
    if (alt) {
      // Inlaid pulls with a central latch on the alternate cabinet fronts.
      box(x, y - .021, z, width * .85, .072, .102, dark, .026);
      box(x, y - .059, z - .024, width * .67, .052, .039, color, .013);
      return;
    }
    for (const a of sides) rod(x + a * width * .43, y, z, x + a * width * .43, y - .066, z, .027, color);
    rod(x - width / 2, y - .066, z, x + width / 2, y - .066, z, .034, color);
  }

  function knob(x, y, z, radius, i) {
    dot(x, y, z, radius, trim, .039);
    dot(x, y - .031, z, radius * .75, cheap && i === 0 ? "red" : dark, .042);
    box(x, y - .077, z, .028, .013, radius * 1.16, lights, .004, 0, 0, .8 - i * .31);
  }

  function base(h = H, controls = 0, open = false) {
    feet(alt && !luxe && !heritage);
    box(0, 0, .24, X * 2, Y * 2, .115, trim, rounding);
    const lo = .288, hi = h - .155;
    if (open) {
      for (const a of sides) for (const b of sides) {
        const x = a * (X - .085), y = b * (Y - .082);
        cyl(x, y, (lo + hi) / 2, heavy ? .081 : .057, hi - lo + .038, trim);
        if (luxe || heritage) cyl(x, y, hi - .07, .059, .15, lip, .105);
      }
      line(3, X * 1.55, (x, i) => {
        for (let k = 0; k < 3 + i; k++) cyl(x, 0, .32 + k * .043, .168, .049, "cream", .209);
      });
    } else {
      const doorTop = hi - (controls ? .26 : 0);
      box(0, 0, (lo + hi) / 2, 2 * X, 2 * Y, hi - lo, casing, rounding);
      casingDetails(lo, hi);
      const count = alt ? (w >= 3 && !heavy ? 3 : 2) : heavy ? 3 : retro ? 1 : 2;
      const span = 2 * X - .24, doorHeight = doorTop - lo - .06;
      line(count, span, (x, i) => {
        const z = (lo + doorTop) / 2, width = span / count - .04;
        box(x, -Y, z, width, .055, doorHeight, luxe || heritage ? lip : dark, .024);
        box(x, -Y - .024, z, width - .08, .052, doorHeight - .068,
          wood ? "oak" : cheap && !i ? "#b2ae84" : casing, .023);
        if (cheap && !i) patch(x, -Y - .058, z, Math.min(.88, doorHeight * 1.35));
        else handle(x, -Y - .033, doorTop - .15, Math.min(.6, width * .52), wood ? "iron" : lip);
        if (luxe) box(x, -Y - .052, z - .061, .129, .014, .129, lip, .006, 0, 0, pi / 4);
      });
      if (controls) {
        box(0, -Y, hi - .122, 2 * X - .18, .071, .245, dark);
        if (luxe || pro) box(0, -Y - .038, hi - .215, 2 * X - .32, .02, .018, lights, .007);
        line(controls, X * 1.75, (x, i) => knob(x, -Y - .035, hi - .115, .086, i));
      }
    }
    deck(h);
  }

  function backsplash(height) {
    if (alt) height += .178;
    const y = Y - .041;
    box(0, y, H + height / 2, 2 * X + .018, .182, height, casing, .045);
    box(0, y, H + height, 2 * X + .044, .204, .06, lip);
    grate(0, y, H + height + .032, 1.7 * X, Math.floor(10 * X), dark);
    if (height > .27) {
      box(0, y - .092, H + height * .5, X * .64, .055, .175, dark);
      line(5, X * .5, (x, i) => dot(x, y - .121, H + height * .5, .042, i === 2 ? lights : accent, .011));
    }
    if (cheap) patch(0, y + .092, H + height * .5, .45);
    if (alt) {
      for (const a of sides) {
        cyl(a * (X - .129), y, H + height + .119, .04, .226, trim);
        box(a * X * .56, y - .096, H + height * .48, .36, .078, .139, lip);
      }
      box(0, y - .071, H + height + .237, X * 2, .338, .095, casing, .043);
      box(0, y - .202, H + height + .187, X * 1.735, .051, .036, lights, .011);
    }
  }

  function range() {
    const columns = !alt && (cheap || wood) ? 2 : 3;
    base(H, columns * 2);
    backsplash(core ? .12 : heavy ? .48 : .32);
    box(0, -.09, H + .026, X * 2 - .11, 2 * Y - .27, .061, "iron");
    const pitch = Math.min((2 * X - .2) / columns, Y - .16);
    line(columns, X * 2 - .24, x => line(2, Y * 2 - .28, (y, row) => {
      group(x, y - .084, H + .064, cheap && !row ? .145 : 0, () => {
        cyl(0, 0, 0, pitch * .428, .036, luxe ? "gold" : "black");
        cyl(0, 0, .025, pitch * .282, .052, luxe ? "led" : "steel");
        cyl(0, 0, .059, pitch * .187, .052, "iron");
        for (let k = 0; k < 6; k++) {
          const angle = k * pi / 3;
          box(Math.cos(angle) * pitch * .346, Math.sin(angle) * pitch * .346, .081,
            pitch * .293, .07, .085, heavy ? "black" : luxe ? "brass" : "#4c5054", .018, angle);
        }
      });
    }));
    if (alt) {
      // Low saute pan and three fried eggs replace the stockpot.
      const x = (X - .12) * (1 - 1 / columns), y = (Y - .14) / 2 - .084;
      const r = pitch * .413;
      cyl(x, y, H + .245, r * .83, .127, trim, r);
      cyl(x, y, H + .308, r * .907, .02, "iron");
      rod(x, y - r * .857, H + .252, x - .063, y - r - .508, H + .403, .058, dark);
      for (let k = 0; k < 3; k++) {
        const a = k * pi / 1.5;
        const u = x + r * .448 * Math.sin(a), v = y + r * .448 * Math.cos(a);
        ball(u, v, H + .331, r * .337, r * .371, .029, "white", a);
        ball(u, v, H + .357, r * .163, r * .159, .044, "#fca328");
      }
    } else if (!core && !pro) {
      const x = -(X - .12) * (1 - 1 / columns), y = (Y - .14) / 2 - .084;
      const r = pitch * .37, c = cheap ? "#957157" : heritage || wood ? "copper" : lip;
      cyl(x, y, H + .36, r * .88, .36, c, r);
      for (const a of sides) box(x + a * r, y, H + .425, .22, .114, .082, trim);
      cyl(x, y, H + .56, r + .037, .052, c);
      ball(x, y, H + .575, r, r, .12, c);
      cyl(x, y, H + .697, .071, .088, dark, .085);
    }
  }

  function griddle() {
    base(H, 4);
    backsplash(heavy ? .53 : .26);
    for (const a of sides) box(a * (X - .025), -.014, H + .132, .095, Y * 2 - .12, .26, metal);
    box(0, .013, H + .022, X * 2 - .154, Y * 2 - .41, .048, "iron");
    box(0, -Y + .096, H + .014, X * 2 - .18, .127, .028, dark, .013);
    box(0, -Y + .096, H + .033, X * .67, .138, .024, lip, .01);
    if (alt) {
      // Breakfast griddle with stacks of pancakes and a scraped grease channel.
      line(3, X * 1.688, (x, i) => line(2, Y * 1.227, (y, j) => {
        const layers = 1 + (i + j) % 3;
        for (let k = 0; k < layers; k++) {
          cyl(x, y, H + .082 + k * .064, .207, .062, "#d38a3d", .193);
          cyl(x, y, H + .114 + k * .064, .177, .016, "#ad5926");
        }
        if (i !== j) box(x, y, H + .093 + layers * .064, .128, .103, .059, "#ffd879", .021, .481);
      }));
      return;
    }
    if (n === 27) return;
    // Ridge marks on the hot half of the plate. A contrasting cut face on the fish.
    line(9, X - .28, x => box(x + X / 2, 0, H + .059, .043, Y * 1.25, .024, "#59616a", .008));
    group(-X * .42, .05, H + .054, -.23, () => {
      box(0, 0, .069, .81, .48, .14, "#ea7a4e", .062);
      line(4, .621, x => box(x, 0, .14, .031, .413, .013, "#ffcb91", .006, -.19));
      for (const a of sides) ball(a * .072, .048, .164, .13, .049, .033, "green", a * .64);
    });
    if (cheap) box(.58, .56, H + .067, .39, .15, .02, "#83512e", .01, .14);
  }

  function fryer() {
    const count = alt ? (heavy || luxe ? 2 : 3) : heavy || pro || luxe ? 3 : 2;
    base(H, count);
    backsplash(.443);
    const width = (X * 2 - .11) / count - .092, depth = Y * 1.21;
    line(count, X * 2 - .11, (x, i) => {
      box(x, .064, H + .024, width + .07, depth + .168, .05, "iron");
      box(x, .064, H + .06, width, depth, .032, "#975323");
      line(7, width, dx => box(x + dx, .064, H + .089, .024, depth, .022, metal, .009));
      line(5, depth, dy => box(x, .064 + dy, H + .096, width, .028, .022, metal, .009));
      for (const a of sides) {
        box(x + a * width * .5, .064, H + .131, .041, depth, .148, lip);
        box(x, .064 + a * depth * .5, H + .13, width + .025, .048, .15, lip);
        rod(x + a * .112, .065 - depth / 2, H + .185, x, -Y + .255, H + .364, .024, metal);
      }
      rod(x, -Y + .255, H + .364, x, -Y + .012, H + .473, .068, cheap && !i ? "tape" : accent);
      if (alt && i === count - 1) {
        // A drained basket resting above the oil on its rear hooks.
        for (const a of sides) {
          box(x + a * width * .456, .469, H + .242, .044, .451, .044, lip);
          box(x + a * width * .456, .694, H + .336, .044, .041, .221, lip);
        }
        line(6, width * .81, dx => cyl(x + dx, .316 + .107 * Math.sin(dx * 18), H + .163, .081, .153, "#c5722a", .064));
      } else if (!i || luxe) {
        line(8, width * .76, (dx, k) => box(x + dx, k % 2 ? .17 : -.08, H + .154 + k % 3 * .032,
          .083, .47, .087, k % 2 ? "#f7c655" : "#ef922d", .019, (k % 3 - 1) * .53, .13));
      }
    });
  }

  function oven(combi) {
    const h = combi ? 2.84 : cheap ? 1.81 : heavy ? 2.21 : 2.05;
    feet();
    box(0, 0, .259, X * 2, Y * 2, .108, trim);
    box(0, 0, (h + .27) / 2, X * 2, Y * 2, h - .27, casing, rounding);
    casingDetails(.3, h - .12);
    deck(h);
    const count = alt ? (combi ? 3 : 2) : combi ? 2 : 1, span = h - .52, width = 2 * X - .7;
    line(count, span, (dz, k) => {
      const z = dz + h * .5 + .15, height = span / count - .08, x = -.234;
      box(x, -Y, z, width, .097, height, lip, .037);
      box(x, -Y - .048, z, width - .13, .039, height - .112, "black", .017);
      box(x, -Y - .071, z, width - .26, .027, height - .236, "glass", .012);
      line(combi ? 2 : 3, height * .53, dy => {
        box(x, -Y - .087, z + dy, width - .41, .013, .025, k ? "steel" : "#de9361", .005);
      });
      box(x - width * .4, -Y - .089, z, .029, .018, height * .61, "glow", .008);
      const hx = x + width / 2 - .108;
      for (const a of sides) dot(hx, -Y - .073, z + a * height * .26, .039, trim, .029);
      rod(hx, -Y - .099, z - height * .32, hx, -Y - .099, z + height * .32, .039, trim);
    });
    const cx = X - .325;
    box(cx, -Y, .16 + h / 2, .423, .085, span - .072, dark);
    box(cx, -Y - .052, h - .56, .342, .028, .311, "glass");
    if (cheap) patch(cx, -Y - .066, h - .56, .597);
    else line(3, .23, (dx, i) => box(cx + dx, -Y - .071, h - .575, .039, .014, .084 + i * .045, lights, .004));
    line(combi ? 4 : 3, h - 1.121, (dz, i) => knob(cx, -Y - .043, dz + (h - .417) * .5, .095, i));
    if (alt) {
      // Twin louvered cooling blocks protect the fan openings.
      for (const a of sides) {
        const x = a * X * .44;
        box(x, -.178, h + .071, X * .739, Y * 1.101, .137, trim, .057);
        box(x, -.178, h + .145, X * .632, Y * .96, .043, dark);
        line(8, Y * .881, dy => box(x, dy - .178, h + .191, X * .607, .118, .056, metal, .023, 0, .41));
      }
    } else line(combi ? 2 : 1, X * 1.76, x => {
      const r = combi ? .458 : .676;
      cyl(x, -.16, h + .05, r, .105, trim);
      cyl(x, -.16, h + .11, r - .066, .046, "black");
      for (let i = 0; i < 8; i++) {
        const a = i * pi / 4;
        ball(x + Math.cos(a) * r * .5, -.16 + Math.sin(a) * r * .5, h + .134,
          r * .327, r * .138, .029, luxe ? "gold" : metal, a + .432);
      }
      cyl(x, -.16, h + .162, .122, .076, accent);
    });
    box(0, Y - .288, h + .115, 2 * X - .29, .437, .222, casing);
    grate(0, Y - .288, h + .232, X * 1.6, 13, dark);
    if (combi || heritage || heavy) {
      for (const a of sides) {
        cyl(a * (X - .28), Y - .288, h + .366, .144, .382, lip);
        cyl(a * (X - .28), Y - .288, h + .544, .164, .122, trim, .194);
        cyl(a * (X - .28), Y - .288, h + .609, .124, .014, dark);
      }
    }
  }

  function bottle(x, y, z, c, radius = .089, pump = false) {
    cyl(x, y, z + radius * 1.28, radius, radius * 2.56, c);
    cyl(x, y, z + radius * 2.8, radius, radius * .59, c, radius * .46);
    cyl(x, y, z + radius * 3.344, radius * .459, radius * .59, pump ? "black" : "cream");
    if (pump) box(x + radius * .497, y, z + radius * 3.67, radius * 1.76, .07, .06, "black");
  }

  function prep() {
    base();
    const count = core ? 6 : heavy ? 7 : cheap ? 4 : 5;
    const depth = core ? .287 : .462, y = Y - depth * .5;
    const span = X * 2 - .147, bw = span / count;
    const bins = ["#9dabae", "#9fa66e", "#edc575", "#cb7354", "cream", "#93879e", "#689876"];
    box(0, y, H + .063, span + .107, depth + .09, .127, metal);
    line(count, span, (x, i) => {
      box(x, y, H + .132, bw - .025, depth, .059, dark);
      box(x, y, H + .162, bw - .061, depth - .04, .058, bins[i]);
      if (core || i % 2) cyl(x, y, H + .206, .053, .055, lip);
      else line(4, bw * .72, (dx, k) => ball(x + dx, y + (k % 2 ? .052 : -.052), H + .226,
        .084, .077, .063, [ "green", "red", "#e89031", "green" ][(i + k) % 4]));
    });
    if (alt) {
      // A raised condiment rail with individual ceramic spice jars.
      for (const a of sides) cyl(a * (X - .087), y, H + .348, .047, .622, trim);
      box(0, y, H + .653, 2 * X, .298, .081, lip);
      line(count, span, (x, i) => {
        cyl(x, y, H + .795, .116, .208, bins[i]);
        cyl(x, y, H + .921, .127, .054, dark);
        cyl(x, y, H + .965, .031, .042, lip);
      });
    }
    const by = core ? -.152 : -.309;
    box(0, by, H + .045, X * 1.16, core ? .319 : .813, .086, core || pro ? "cream" : "oak", .037);
    if (core) return;
    for (const a of sides) {
      bottle(-X + .29, by + a * .177, H, a === 1 ? "red" : "#dba832", .116);
      cyl(X - .283, by + a * .184, H + .109, .112, .205, "cream", .158);
      cyl(X - .283, by + a * .184, H + .215, .133, .013, a === 1 ? "#c24232" : "#508643");
    }
    line(3, .468, (dx, i) => {
      cyl(dx - .44, by, H + .11 + i * .03, .138, .051, "#ec523b");
      cyl(dx - .44, by, H + .14 + i * .03, .072, .011, "#f88e54");
    });
    for (let i = 0; i < 4; i++) ball(.32 + i * .087, by, H + .145, .087, .186, .062, "green", i * .51);
  }

  function pass() {
    base(H, 0, true);
    const h = H + (cheap ? (s.mesh ? .82 : .663) : luxe ? 1.12 : .89);
    const shade = core || heritage ? "copper" : lip;
    for (const a of sides) {
      cyl(a * (X - .093), .04, (h + H) / 2, .061, h - H, trim);
      cyl(a * (X - .093), .04, H + .063, .106, .127, lip);
    }
    box(0, .04, h, X * 2, .214, .133, shade, .052);
    box(0, .04, h - .078, X * 2 - .313, .141, .036, "glow", .011);
    rod(-X + .09, .115, h + .083, X - .09, .115, h + .083, .026, trim);
    // Keep the showroom display in the catalogue icons. In the 3D room
    // tickets and food come from service, including an entirely empty pass.
    if (!s.mesh) line(5, X * 1.72, (x, i) => box(x, .164, h - .063 - (i % 2) * .058, .166, .023, .289, "cream", .008, 0, -.139, cheap ? i * .09 : .033));
    const count = alt ? (luxe || pro ? 3 : 2) : cheap ? 2 : luxe || pro ? 4 : 3;
    if (s.mesh) s.passSlots = [];
    line(count, X * 1.74, (x, i) => {
      if (s.mesh) {
        // Godot metres, aligned to the lamp and just above the steel deck.
        s.passSlots.push([x * .5, (H + .002) * .5, .01]);
      } else {
        const y = d === 1 ? -.071 : -.254;
        cyl(x, y, H + .051, .193, .089, "cream", .289);
        cyl(x, y, H + .093, .246, .013, luxe ? "gold" : "#daceb0");
        if (!(core && !alt)) {
          if (luxe || (heritage && i === 1)) {
            ball(x, y, H + .109, .242, .242, .195, lip);
            cyl(x, y, H + .31, .051, .073, trim, .069);
          } else {
            ball(x, y, H + .142, .157, .113, .064, i % 2 ? "#bf622d" : "#eb912d");
            ball(x - .09, y - .061, H + .158, .072, .083, .044, "green");
          }
        }
      }
      if (core && !alt) return;
      cyl(x, .036, h - .164, .043, .287, trim);
      if (alt) {
        box(x, .036, h - .328, .512, .319, .154, casing, .036);
        box(x, .036, h - .417, .452, .264, .055, "glow", .019);
      } else {
        cyl(x, .036, h - .326, .208, .183, i % 2 && cheap ? "red" : shade, .072);
        cyl(x, .036, h - .431, .171, .03, "glow");
      }
    });
    if (alt) {
      box(0, .046, h + .139, X * 2, .548, .118, worktop, .045);
      line(6, X * 1.707, x => box(x, .046, h + .217, .23, .331, .045, "cream", .018, .051));
    }
    if (cheap) box(-.7, .04, h, .194, .226, .15, "tape", .023, .101);
  }

  function dishwasher() {
    base();
    const hoodWidth = X * .806, h = core ? 1.91 : heavy ? 2.661 : cheap ? 2.103 : 2.406;
    for (const a of sides) {
      // Conveyor rails and plate racks on opposite sides of a lift-up hood.
      box(0, a * (Y - .097), H + .08, X * 2, .132, .17, lip);
      const x = X * .69, span = X * .45;
      line(8, 2 * Y - .412, y => box(a * x, y, H + .048, span + .13, .064, .09, metal));
      box(a * x, 0, H + .12, span, Y * 1.27, .071, accent);
      for (const b of sides) {
        box(a * x, b * Y * .61, H + .227, span, .053, .194, trim);
        box(a * x + b * span * .48, 0, H + .227, .05, Y * 1.27, .194, trim);
      }
      line(core ? 4 : 5, span * .83, dx => {
        line(2, Y * 1.15, y => {
          const r = Y * .236;
          rod(a * x + dx - .027, y, H + .163 + r, a * x + dx + .013, y, H + .155 + r, r, "cream", r * .84);
        });
      });
    }
    const topWidth = hoodWidth + .099;
    box(0, 0, (H + h) / 2 + .065, hoodWidth, 2 * Y - .05, h - H - .13, casing, rounding);
    box(0, 0, h, topWidth, Y * 2 + .031, .164, lip, .058);
    box(0, 0, h + .074, hoodWidth - .119, 2 * Y - .29, .084, core ? "#728ca6" : worktop);
    if (alt) {
      // A second steam hood over the washing tunnel with a side extraction stack.
      box(0, 0, h + .241, hoodWidth * .88, Y * 1.49, .243, casing, .068);
      grate(0, -.39 * Y, h + .368, hoodWidth * .737, 7, dark);
      grate(0, -.119 * Y, h + .368, hoodWidth * .737, 7, dark);
      cyl(0, Y * .402, h + .502, .2, .31, lip);
      cyl(0, Y * .402, h + .683, .244, .107, trim);
      cyl(0, Y * .402, h + .737, .175, .022, "black");
    } else if (cheap) {
      for (const a of sides) box(0, .24, h + .127, .734, .137, .018, "tape", .008, a * .728);
    } else if (!core) {
      grate(0, Y * .41, h + .121, hoodWidth * .731, 8, dark);
      grate(0, Y * .65, h + .121, hoodWidth * .731, 8, dark);
    }
    for (const a of sides) {
      box(0, a * (Y + .017), h - .252, hoodWidth * .79, .095, .228, dark);
      line(4, hoodWidth * .61, (dx, i) => dot(dx, a * Y + (a < 0 ? -.05 : .077), h - .245, .047, i ? accent : lights, .034));
      handle(0, a * Y + (a > 0 ? .101 : 0), H + .228, hoodWidth * .82);
      box(a * (hoodWidth * .5 + .014), Y - .189, (h + H) / 2, .095, .137, h - H, trim);
    }
  }

  function tap(x, y, z, high) {
    const r = high ? .306 : .197, h = z + (alt ? .841 : high ? .635 : .371);
    cyl(x, y, z + .055, .106, .11, trim);
    rod(x, y, z + .068, x, y, h, .046, lip);
    for (let i = 0; i < 9; i++) {
      const a = i * pi / 9, b = (i + 1) * pi / 9;
      rod(x, y - r + r * Math.cos(a), h + r * Math.sin(a),
        x, y - r + r * Math.cos(b), h + r * Math.sin(b), .046, cheap && i === 6 ? "tape" : lip);
    }
    cyl(x, y - 2 * r, h - .07, .076, .166, dark, .058);
    cyl(x, y - 2 * r, h - .146, .079, .048, metal);
    if (alt) {
      line(8, .572, dz => cyl(x, y, z + .503 + dz, .068, .021, trim));
      cyl(x, y - 2 * r, h - .237, .09, .19, accent, .071);
      cyl(x, y - 2 * r, h - .346, .124, .075, lip, .083);
      rod(x, y, h - .237, x, y - 2 * r, h - .237, .022, metal);
    }
    for (const a of sides) {
      rod(x, y, z + .094, x + a * .214, y, z + .094, .04, lip);
      cyl(x + a * .204, y, z + .144, .071, .12, trim);
      cyl(x + a * .204, y, z + .212, .055, .026, a > 0 ? "#3899eb" : "red");
    }
  }

  function sink(mop) {
    const h = mop ? .831 : H, count = n === 34 ? 3 : mop || core || (cheap && !alt) ? 1 : 2;
    const rack = n === 34 ? 0 : mop ? .397 : core ? .602 : .752;
    const span = 2 * X - rack - .04, depth = 2 * Y - .28, y = -.111;
    // The deck is the base of the well. Separate rim and outer walls leave a
    // real recess with visible pipes, drain holes and a front apron.
    base(h - (mop ? .132 : .205));
    const thickness = mop ? .162 : .235;
    for (const a of sides) {
      box(a * X, 0, h - thickness * .42, .136, 2 * Y + .131, thickness, worktop, .041);
      box(0, y + a * (depth * .5 + .026), h - thickness * .42, 2 * X, .107, thickness, metal, .035);
      box(0, y + a * (depth * .5 + .026), h + .021, 2 * X, .083, .045, lip, .018);
    }
    box(0, Y - .106, h - thickness * .42, X * 2, .331, thickness, worktop);
    box(0, Y - .019, h + .164, 2 * X + .067, .112, .344, casing);
    box(0, Y - .019, h + .339, 2 * X + .082, .131, .045, trim);
    line(count, span, (dx, i) => {
      const x = dx - rack * .5, width = span / count, z = h - thickness + .071;
      box(x, y, z, width - .068, depth - .089, .058, "#51626d");
      box(x, y, z + .027, width - .151, depth - .171, .039, i % 2 ? "#77b2bc" : "#93a8b3");
      if (i) box(x - width / 2, y, h - thickness * .42, .091, depth, thickness, metal);
      cyl(x, y, z + .062, .147, .037, "chrome");
      cyl(x, y, z + .081, .111, .038, "iron");
      cyl(x, y, z + .104, .047, .023, "steel");
      if (i % 2 || mop) {
        line(5, width * .47, (bx, k) => ball(x + bx, y - .403 + .06 * (k % 2), z + .061,
          .096, .096, .082 + .039 * (k % 2), "#d8f3f9"));
      }
      if (count < 3 || i === 1) tap(x, Y - .184, h + .028, !core && !mop);
    });
    if (rack) {
      const x = X - rack / 2;
      box(x, y, h - thickness * .42, rack, depth, thickness, metal);
      line(8, depth - .16, dy => box(x, y + dy, h + .026, rack - .068, .04, .039, lip, .019));
      bottle(x - .026, Y * .436, h + .041, "#cb7133", mop ? .104 : .135, true);
      if (mop && alt) {
        // A coiled hose on the basin floor in place of the upright mop.
        for (let k = 0; k < 2; k++) {
          const radius = .284 + k * .124, z = h - .013;
          for (let j = 0; j < 14; j++) {
            const a = j * pi / 7, b = (j + 1) * pi / 7;
            rod(-.206 + radius * Math.cos(a), y + radius * Math.sin(a), z,
              -.206 + radius * Math.cos(b), y + radius * Math.sin(b), z, .067, luxe ? "brass" : "green");
          }
        }
        rod(.199, y, h - .013, .332, .353, h + .162, .054, "green");
        rod(.332, .353, h + .162, .384, .527, h + .196, .073, lip);
      } else if (mop) {
        for (let i = 0; i < 7; i++) {
          const a = i * pi / 3.5;
          rod(x, -.43, h + .256, x + .154 * Math.cos(a), -.43 + .154 * Math.sin(a), h + .059, .051, "cream");
        }
        cyl(x, -.43, h + .293, .097, .136, accent);
        rod(x, -.43, h + .323, x - .42, .071, h + 1.753, .043, cheap ? "plywood" : trim);
        ball(x - .42, .071, h + 1.753, .068, .068, .08, accent);
      } else {
        box(x, -.51, h + .123, rack * .738, .389, .151, cloth, .042, .098);
        box(x, -.542, h + .2, rack * .738, .045, .014, trim, .006, .098);
      }
    }
  }

  function sorter() {
    const h = core ? 1.087 : cheap ? 1.036 : 1.287;
    feet(heavy);
    box(0, 0, .236, 2 * X + .133, 2 * Y + .108, .114, trim);
    const count = cheap && !alt ? 2 : 3, width = 2 * X / count;
    line(count, X * 2, (x, i) => {
      const c = ["#4d575d", "#3083c0", "#eea62c"][i];
      group(x, 0, 0, cheap && !i ? -.077 : 0, () => {
        if (retro) {
          cyl(0, 0, (h + .27) * .5, width * .397, h - .27, casing, width * .488);
          cyl(0, 0, h, width * .5, .107, lip);
          cyl(0, 0, h + .066, width * .45, .102, c, width * .4);
        } else {
          box(0, 0, (h + .272) / 2, width - .044, 2 * Y - .036, h - .273, casing, .062);
          box(0, 0, h, width - .017, 2 * Y, .114, lip, .046);
          box(0, 0, h + .061, width - .085, 2 * Y - .101, .119, c, .055);
          for (const a of sides) {
            box(0, a * (Y - .021), h - .251, width * .578, .043, .178, c);
            box(0, a * (Y - .046), h - .063, width * .62, .121, .132, trim);
          }
        }
        const size = Math.min(width * .285, Y * .56);
        if (alt) {
          // Tilted swing flaps in raised rims replace the uncovered openings.
          box(0, 0, h + .156, width * .713, size * 2, .091, dark);
          box(0, 0, h + .225, width * .649, size * 1.88, .051, c, .018, 0, .377);
          box(0, 0, h + .263, width * .677, .051, .047, trim);
        } else if (i === 1) box(0, 0, h + .121, width * .621, .123, .014, "black", .006);
        else cyl(0, 0, h + .121, size, .013, "black");
        if (cheap) patch(0, -Y - .044, .629, .84);
        if (luxe || wood) {
          for (const a of sides) line(5, width * .803, dx => {
            box(dx, a * Y, .614, wood ? .102 : .045, .044, .514, wood ? "oak" : "gold", .02);
          });
        }
        if (!retro) box(0, -Y - .03, .301, width * .49, .16, .062, trim);
      });
    });
    if (luxe || heavy || pro) {
      for (const a of sides) cyl(a * X * .923, Y - .07, h + .375, .046, .76, trim);
      box(0, Y - .082, h + .663, X * 2, .173, .254, casing);
      line(3, X * 2, x => box(x, Y - .173, h + .663, width * .56, .019, .051, lights, .009));
    }
  }

  function cleanup() {
    const h = .351, bucket = cheap ? "#eaaa31" : accent;
    feet(true);
    box(0, 0, h - .069, 2 * X + .14, 2 * Y + .133, .148, trim, .063);
    for (const a of sides) {
      rod(X - .076, a * .299, h, X - .009, a * .299, H, .046, lip);
      box(0, a * Y, h + .022, 2 * X, .091, .114, casing, .036);
    }
    rod(X - .009, -.35, H, X - .009, .35, H, .071, cheap ? "tape" : dark);
    // Mop bucket, rollers and foot-operated wringer.
    group(-.414, 0, h, cheap ? .117 : 0, () => {
      if (alt) {
        box(0, 0, .274, .733, .713, .549, bucket, .12);
        box(0, 0, .554, .761, .74, .083, lip);
        box(0, 0, .59, .623, .619, .037, "#6194ac");
      } else {
        cyl(0, 0, .274, .292, .549, bucket, .37);
        cyl(0, 0, .554, .393, .083, lip);
        cyl(0, 0, .59, .328, .037, "#6194ac");
      }
      for (const a of sides) {
        box(-.065, a * .257, .719, .439, .069, .34, casing);
        rod(-.072 + a * .097, -.24, .766, -.072 + a * .097, .24, .766, .082, "cream");
        dot(0, .312 * a, .462, .058, trim);
      }
      rod(-.248, .222, .697, -.352, .236, 1.191, .036, metal);
      rod(-.352, .236, 1.191, -.352, .004, 1.191, .058, dark);
      if (cheap) patch(0, -.351, .297, .72);
    });
    box(.431, 0, .482, .55, .697, .263, casing);
    bottle(.407, -.154, .6, "#54a4b0", .128, true);
    bottle(.304, .144, .6, "#e67640", .112);
    rod(.567, .14, .57, .364, .17, 1.996, .048, wood ? "oak" : trim);
    if (alt) {
      cyl(.363, .17, 1.994, .237, .096, accent);
      cyl(.363, .17, 2.09, .258, .132, cloth, .229);
      cyl(.363, .17, 2.157, .164, .027, dark);
    } else {
      box(.363, .17, 1.974, .567, .132, .117, accent, .043);
      box(.363, .17, 2.059, .597, .15, .063, dark);
    }
    if (n === 42 || heavy || luxe) {
      // Collapsible caution placard with a raised pictogram.
      box(.224, -.346, 1.035, .493, .07, 1.237, luxe ? trim : "#ffb821", .028, 0, -.116);
      box(.224, -.336, 1.521, .273, .066, .076, dark);
      box(.224, -.399, 1.088, .065, .045, .222, dark);
      dot(.224, -.409, .899, .042, dark);
    }
  }

  function glassRack() {
    feet(true);
    for (const a of sides) for (const b of sides) cyl(a * .764, b * .764, 1.113, .057, 1.8, trim);
    line(3, 1.807, dz => {
      const z = .858 + dz;
      box(0, 0, z, 1.726, 1.726, .093, casing);
      for (const a of sides) {
        box(0, a * .826, z + .127, 1.717, .074, .223, trim);
        box(a * .826, 0, z + .127, .073, 1.711, .223, trim);
      }
      if (alt) {
        line(3, 1.431, x => line(2, 1.413, y => {
          cyl(x, y, z + .096, .155, .066, "#cde7ee");
          cyl(x, y, z + .229, .036, .238, "#b4dce5");
          cyl(x, y, z + .381, .054, .238, "#78abb6", .202);
          cyl(x, y, z + .505, .205, .044, "#d6f4f4");
          cyl(x, y, z + .532, .173, .019, "#477986");
        }));
      } else line(3, 1.431, x => line(3, 1.431, y => {
        cyl(x, y, z + .243, .113, .397, "#96c1d3", .174);
        cyl(x, y, z + .442, .18, .039, "#d6f4f4");
        cyl(x, y, z + .467, .142, .022, "#587482");
      }));
    });
  }

  function drain() {
    box(0, 0, .033, .938, .938, .066, "steel");
    box(0, 0, .066, .733, .733, .019, "iron", .008);
    for (const a of sides) for (const b of sides) {
      cyl(a * .404, b * .404, .069, .039, .016, dark);
      box(a * .404, b * .404, .081, .049, .012, .011, "chrome", .004, a * pi / 4);
    }
    if (alt) {
      cyl(0, 0, .081, .354, .027, lip);
      cyl(0, 0, .101, .309, .022, "black");
      for (let k = 0; k < 8; k++) box(0, 0, .124, .673, .039, .037, "steel", .013, k * pi / 8);
      cyl(0, 0, .147, .111, .036, lip);
    } else line(7, .74, x => {
      box(x, 0, .077, .054, .766, .047, "chrome", .016);
      box(0, x, .073, .775, .041, .029, "steel", .011);
    });
  }

  const variations = [
    range, () => oven(false), griddle, fryer, prep, pass, () => oven(true), dishwasher,
    () => sink(false), () => sink(true), sorter, cleanup,
  ];
  const individual = {
    8: range, 9: prep, 10: pass, 11: dishwasher, 12: () => sink(false), 13: sorter,
    25: pass, 26: range, 27: griddle, 28: () => oven(false), 29: prep, 33: dishwasher,
    34: () => sink(false), 35: glassRack, 36: drain, 42: cleanup,
  };
  const model = individual[n] ?? variations[Math.floor((n - 107) / 6)];
  if (!model) throw new Error(`No kitchen design for F${n}`);
  model();
}
