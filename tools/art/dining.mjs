// Furniture in world units. Chairs face local -Y. Each place can rotate as a
// whole around the table, including its setting. Local Z=0 is always the floor.
const sides = [-1, 1];
const quarter = Math.PI / 2;
const row = (count, span) =>
  Array.from({ length: count }, (_, i) => span * ((i + .5) / count - .5));

export function dining(s) {
  const { n, style, box, cyl, ball, rod, group } = s;
  const second = s.second === true;
  const standalone = n === 20 || n === 21 || (n >= 65 && n <= 70);
  const communal = n >= 59 && n <= 64;
  const booth = n === 3 || n === 19 || (n >= 71 && n <= 76);
  const cafe = n === 1 || n === 17 || n === 227 || (n >= 47 && n <= 52);
  // The first eight models follow the existing overhead paintings. In
  // particular the core banquette is a long, single-sided arrangement.
  const collection = ({
    1: "walnut", 2: "oak", 3: "diner", 4: "lounge", 17: "bistro",
    18: "club", 19: "garnet", 20: "cafe", 21: "peacock", 227: "patio",
  })[n] ?? style;
  const heritage = ["walnut", "oak", "craftsman"].includes(collection);
  const wood = collection === "oak" ? "oak" : "walnut";
  const imperial = collection === "precision";
  const shabby = collection === "essential";
  const natural = collection === "reclaimed";
  const factory = collection === "endurance";
  const patio = collection === "patio";
  const red = "#d53625";
  const jade = "#0a564b";
  const apricot = "#e98052";
  const moss = "#72934b";
  const indigo = "#344b65";
  const top = 1.15;

  function repair(x, y, z, length, face = false) {
    for (const sign of sides) {
      if (face) box(x, y + sign * .009, z, length, .022, .076, "tape", .006, 0, 0, sign * .68);
      else box(x, y, z + sign * .008, length, .072, .02, "tape", .006, sign * .68);
    }
  }

  function fourFeet(width, depth, color, slope = 0, capped = false) {
    for (const a of sides) for (const b of sides) {
      const x = a * width, y = b * depth;
      rod(x * (1 + slope), y * (1 + slope), .018, x, y, .62, .043, color, .057);
      if (capped) cyl(x * (1 + slope), y * (1 + slope), .049, .048, .098, "brass");
    }
  }

  // Component proportions follow the depth available beside this particular
  // table. Seat height and table clearance stay fixed across the collections.
  function chair(x, y, angle, width, depth, index = 0) {
    group(x, y, 0, angle, () => {
      s.mark(s.anchor(standalone?"chair":"loose"));
      const a = width / 2, b = depth / 2, r = Math.min(a, b);
      if (second && !imperial) {
        if (shabby) {
          // Replacement backboards and a scrap-wood diagonal seat brace.
          box(0, b * .775, .878, width * .931, .089, .124, "plywood", .012, 0, 0, -.073);
          rod(-a * .74, b * .8, .852, a * .533, b * .797, 1.304, .049, "walnut");
          box(-a * .221, b * .812, 1.242, width * .595, .143, .09, "oak", .012, 0, 0, -.127);
          rod(-a * .79, -b * .728, .18, a * .72, -b * .728, .572, .031, "iron");
        } else if (heritage) {
          for (const side of sides) {
            rod(a * .79 * side, b * .835, 1.333, 0, b * .845, 1.539, .047, wood);
            rod(a * .72 * side, b * .796, .706, -a * .676 * side, b * .8, 1.259, .031, "brass");
          }
          ball(0, b * .836, 1.461, .079, .061, .123, "brass");
          ball(0, b * .839, 1.451, .042, .067, .062, "teal");
        } else if (factory) {
          cyl(0, 0, .38, .096, .133, "#e39627", .129);
          rod(-a * .62, r * .729, 1.238, a * .62, r * .729, 1.238, .039, "steel");
          for (const side of sides)
            rod(side * r * .672, r * .729, .911, side * a * .62, r * .729, 1.238, .029, "steel");
          box(0, r * .725, 1.246, r * .835, .121, .085, "#e39627", .037);
        } else if (natural || patio) {
          for (const side of sides) {
            rod(side * a * .82, b * .835, 1.411, side * a * .66, b * .738, .625, .031, "copper");
            box(side * a * .53, -.094, .839, .1, .114, .171, "oak", .024);
            rod(side * a * .53, -.145, .926, side * a * .703, b * .759, .967, .048, "pine");
          }
          box(0, b * .83, 1.359, width * .954, .089, .107, "pine", .044);
        } else if (collection === "peacock") {
          for (const side of sides) {
            rod(side * .297, .235, 1.169, side * .143, .283, 1.739, .037, "brass");
            ball(.142 * side, .268, 1.579, .182, .099, .199, "#426b94");
            ball(.128 * side, .265, 1.567, .032, .112, .032, "brass");
          }
        } else {
          const color = collection === "lounge" || collection === "club" ? "teal" : "red";
          const level = collection === "cafe" ? 1.32 : 1.381;
          for (const side of sides)
            rod(a * .796 * side, b * .769, 1.056, a * .696 * side, b * .735, level, .041, "brass");
          rod(-a * .808, b * .737, level, a * .808, b * .737, level, .079, color);
          for (const side of sides) ball(a * .808 * side, b * .737, level, .04, .081, .081, "brass");
        }
      }
      if (shabby) {
        // Mismatched cafeteria chairs with repairs visible from both aisles.
        const vinyl = ["#b66039", "#829383", "#ac873c", "#6a7478"][index % 4];
        const frame = index % 2 ? "oak" : "plywood";
        fourFeet(a * .78, b * .73, frame);
        box(a * .78, -b * .73, .045, .18, .15, .09, "walnut", .008, -.13);
        box(0, 0, .59, width, depth, .115, frame, .02);
        box(0, -.011, .681, width - .025, depth - .04, .102, vinyl, .042, .034);
        for (const side of sides) {
          rod(side * a * .76, b * .74, .52, side * a * .78, b * .82, 1.25, .044, frame);
          if (standalone) rod(side * a * .78, -b * .73, .2, side * a * .78, b * .73, .26, .028, frame);
        }
        box(0, b * .82, 1.098, width, .082, .265, vinyl, .023, 0, 0, index % 2 ? -.084 : .084);
        box(-a * .5, b * .82, 1.102, .082, .097, .287, "tape", .006, 0, 0, -.12);
        repair(a * .22, b * .82 + .054, 1.1, width * .41, true);
        ball(-a * .43, b * -.3, .73, a * .31, b * .26, .009, "#714e31");
        if (!communal) {
          ball(-a * .2, b * -.5, .73, a * .12, b * .1, .009, "#805337");
          repair(a * .4, -.015, .746, a * .78);
          box(a * .55, -b, .672, a * .41, .042, .061, "#e8c783", .018);
          rod(-a * .78, b * .73, .24, a * .78, b * .73, .37, .032, "walnut");
        }
        return;
      }
      if (heritage) {
        const craftsman = collection === "craftsman";
        fourFeet(a * .77, b * .73, wood, .045, standalone);
        box(0, 0, .605, width, depth, .12, wood, .045);
        box(0, -.026, .685, width * .87, depth * .83, .116, craftsman ? "#254f42" : "cream", .052);
        for (const side of sides) {
          const u = side * a * .8;
          rod(u, b * .74, .55, u, b * .84, 1.35, .044, wood);
          ball(u, b * .84, 1.359, .062, .062, .072, "brass");
          if (!communal) rod(u, -b * .75, .23, u, b * .75, .23, .024, wood);
        }
        for (const u of row(standalone ? 5 : 3, width * .63))
          rod(u * .72, b * .76, .645, u, b * .84, 1.29, .025, wood, .032);
        box(0, b * .84, 1.29, width * .92, .084, .125, wood, .04);
        if (craftsman) {
          ball(0, b * .84, 1.34, width * .29, .05, .105, wood);
          ball(0, b * .84, 1.34, .061, .061, .067, "brass");
          if (standalone) for (const u of sides) {
            rod(u * a * .82, -.13, .59, u * a * .82, -.13, .91, .039, wood, .024);
            box(u * a * .82, .053, .933, .095, .47, .066, wood, .026);
            for (const h of [.31, .51, .88, 1.22]) cyl(u * a * .8, b * .77, h, .056, .043, "brass");
          }
        }
        return;
      }
      if (factory) {
        // Spun metal stools, circular foot rail and angled, riveted half-back.
        cyl(0, 0, .049, r * .91, .094, "iron", r * .75);
        cyl(0, 0, .332, .109, .55, "iron", .082);
        cyl(0, 0, .193, r * .74, .046, "steel");
        cyl(0, 0, .59, r * .97, .114, "iron");
        cyl(0, 0, .676, r * .92, .076, "#e39627");
        cyl(0, 0, .716, r * .73, .018, "#a54f19");
        for (const side of sides) {
          rod(side * r * .56, r * .51, .592, side * r * .7, r * .73, 1.072, .035, "steel");
          ball(side * r * .59, r * .719, 1.04, .034, .064, .034, "chrome");
        }
        box(0, r * .717, 1.041, r * 1.61, .083, .23, "iron", .03);
        for (const u of [-.3, 0, .3]) box(u * r, r * .717, 1.037, .043, .091, .136, "#d89029", .01, 0, 0, -.3);
        if (standalone) for (let i = 0; i < 10; i++) {
          const theta = i * Math.PI / 5;
          cyl(Math.cos(theta) * r * .82, Math.sin(theta) * r * .82, .716, .021, .017, "chrome");
        }
        return;
      }
      if (natural || patio) {
        // Folding timber frame with an open slat seat and paired curved rails.
        const leg = patio ? "cream" : "oak";
        const paint = patio ? red : moss;
        for (const side of sides) {
          const u = side * a * .77, v = side * a * .63;
          rod(u, -b * .84, .025, u, b * .77, .599, .045, leg);
          rod(v, b * .84, .025, v, -b * .76, .599, .045, leg);
          ball(u, 0, .31, .063, .049, .049, "brass");
          rod(u, b * .71, .571, u, b * .85, 1.3, .04, leg);
        }
        const slats = standalone ? 6 : 4;
        row(slats, depth * .93).forEach((v, i) =>
          box(0, v, .636, width, depth * .88 / slats, .094, patio ? red : (i % 2 ? "pine" : "oak"), .018));
        for (const h of [.965, 1.2]) box(0, b * .81, h, width * .98, .086, .159, paint, .032);
        if (!communal) for (const side of sides) {
          for (const h of [.965, 1.2]) ball(side * a * .76, b * .81, h, .026, .054, .026, "brass");
          rod(a * -.7, side * b * .6, .104, a * .7, side * b * .6, .104, .032, leg);
        }
        if (standalone) box(0, -.04, .725, width * .87, depth * .73, .11, "#c29959", .048);
        return;
      }
      if (collection === "peacock") {
        // High-backed barrel chair. Walnut runners carry a sapphire shell
        // with a brass piping line that continues around the curved rail.
        for (const side of sides) {
          const u = side * .32;
          box(u, 0, .049, .085, .73, .096, "walnut", .036);
          rod(u, -.294, .063, u, -.236, .594, .046, "walnut", .069);
          rod(u, .29, .064, u, .219, .594, .046, "walnut", .069);
          cyl(u, -.287, .132, .051, .061, "brass");
        }
        box(0, 0, .566, .816, .766, .151, "walnut", .063);
        box(0, 0, .639, .823, .773, .056, "brass", .024);
        box(0, -.022, .717, .803, .74, .156, "#315c81", .074);
        for (const phi of row(11, 3.9)) {
          const u = Math.sin(phi), v = Math.cos(phi);
          const h = .393 + .503 * v;
          cyl(u * .365, v * .34, .612 + h * .5, .08, h, "#253f59");
          ball(u * .365, v * .34, .612 + h, .083, .083, .051, "brass");
          cyl(u * .335, v * .28, .664 + h * .4, .073, h * .8, "#426b94");
        }
        box(0, .17, .978, .532, .187, .345, "#d58942", .084, 0, -.14);
        box(0, .168, .977, .128, .204, .356, "cream", .047, 0, -.14);
        return;
      }
      if (imperial) {
        // Velvet shell with scalloped flutes, a matching rare-metal frame
        // and a tapered pedestal. The shell is decorated on its rear too.
        const velvet = jade, edge = "gold";
        cyl(0, 0, .042, r * .82, .077, edge, r * .57);
        cyl(0, 0, .266, r * .56, .4, velvet, .071);
        cyl(0, 0, .453, .072, .247, edge, r * .68);
        cyl(0, 0, .591, r, .089, edge);
        cyl(0, 0, .68, r * .989, .13, velvet, r * .92);
        const flutes = communal ? 5 : 7;
        row(flutes, 2.47).forEach((phi, i) => {
          const u = r * .834 * Math.sin(phi), v = r * .834 * Math.cos(phi);
          const height = second ? .829 - Math.cos(phi) * .317 : .325 + Math.cos(phi) * .47;
          const radius = r * (communal ? .274 : .206);
          cyl(u, v, .626 + height / 2, radius, height, velvet);
          ball(u, v, .626 + height, radius, radius, .091, edge);
          if (!communal || i % 2 === 0)
            ball(u * 1.236, v * 1.236, .626 + height * .59, .034, .034, .034, edge);
          if (!communal) ball(u * .78, v * .78, .626 + height * .59, .031, .031, .031, edge);
        });
        if (second) {
          // Low central arch and a pearl suspended between the wings.
          ball(0, r * .793, 1.183, .088, .085, .084, "glow");
          cyl(0, 0, .362, .14, .067, "gold", .116);
        }
        if (standalone) {
          for (const side of sides) {
            rod(side * r * .8, -.16, .63, side * r * .8, -.16, .93, .034, edge);
            rod(side * r * .8, -.16, .93, side * r * .8, .145, .936, .045, edge);
          }
          for (const u of [-.11, .11]) for (const v of [-.11, .11])
            ball(u, v, .748, .027, .027, .012, edge);
        }
        return;
      }
      const commercial = collection === "cafe";
      const modern = collection === "hospitality";
      const cloth = commercial ? "#cd552b" : collection === "bistro" ? indigo : modern ? "#cb4e3f" : "teal";
      const rail = commercial || collection === "bistro" ? "iron" : modern ? "cream" : "walnut";
      fourFeet(a * .69, b * .69, rail, .18, standalone);
      box(0, 0, .602, width * .945, depth * .94, .11, rail, .049);
      box(0, -.02, .694, width * .91, depth * .87, .147, cloth, .07);
      for (const side of sides) {
        const u = side * a * .8;
        rod(u, b * .7, .545, u, b * .82, 1.171, .04, rail);
        if (commercial) {
          ball(u, b * .816, 1.163, .05, .054, .041, "steel");
          rod(u, -b * .71, .205, u, b * .71, .205, .021, rail);
        } else {
          box(u, b * .22, .852, width * .18, depth * .71, .441, cloth, .065, -side * .08);
          box(u, b * .22, 1.074, width * .17, depth * .71, .055, rail, .025, -side * .08);
        }
      }
      box(0, b * .763, commercial ? 1.095 : .95, width * .927, depth * .2, commercial ? .211 : .568, rail, .06);
      if (!commercial) {
        box(0, b * .595, .986, width * .76, depth * .229, .457, cloth, .073);
        if (modern) box(0, b * .855, .966, width * .81, .065, .2, apricot, .031);
        else for (const side of sides) box(side * a * .47, b * .83, 1.209, .053, depth * .206, .076, "brass", .015);
      }
    });
  }

  function table(width, depth, round = false) {
    s.mark("table");
    if (second && cafe && !shabby && !natural) round = !round;
    const rim = collection === "diner" ? "chrome" : collection === "bistro" ? "iron" :
      imperial ? "gold" : factory ? "steel" : shabby ? "plywood" : natural ? "walnut" : "brass";
    const finish = heritage ? wood : collection === "garnet" ? "black" :
      collection === "bistro" ? "pine" : collection === "diner" ? "cream" :
      collection === "hospitality" ? "#f6dcba" : patio ? red : imperial ? "marble" : "walnut";
    const layer = (z, h, inset, color, bevel = .026) => {
      if (round) cyl(0, 0, z, width * .5 - inset, h, color);
      else box(0, 0, z, width - inset * 2, depth - inset * 2, h, color, bevel);
    };
    const span = n === 4 ? [-1.17, 1.17] : communal ? [-width * .337, width * .337] : [0];
    if (second && !communal) {
      // The second range uses solid end panels or a fluted disc pedestal.
      if (round) {
        cyl(0, 0, .064, .317, .128, rim, .281);
        cyl(0, 0, .554, .18, .896, finish, .129);
        for (let i = 0; i < 6; i++) {
          const theta = i * Math.PI / 3;
          rod(.233 * Math.cos(theta), .233 * Math.sin(theta), .098,
            .189 * Math.cos(theta), .189 * Math.sin(theta), .962, .036, rim);
        }
        cyl(0, 0, .944, .187, .125, rim, .338);
      } else {
        for (const a of sides) {
          const x = a * width * .337;
          box(x, 0, .502, .141, depth * .681, .993,
            shabby ? "plywood" : factory ? "iron" : natural ? "pine" : finish, .059, 0, 0, shabby ? .081 * a : 0);
          box(x, 0, .05, .202, depth * .864, .092, rim, .036);
          for (const b of sides)
            box(x, b * depth * .326, .527, .146, .065, .914, rim, .024);
          if (shabby) box(x, 0, .439, .209, depth * .78, .139, "tape", .01, 0, a * .146);
          if (imperial) box(x, 0, .084, .214, depth * .854, .03, "glow", .012);
        }
        box(0, 0, .451, width * .674, .136, .152, rim, .038);
        layer(.987, .076, .076, rim);
      }
    } else if (shabby || heritage && !communal) {
      for (const a of sides) for (const b of sides) {
        const x = a * (width * .5 - .123), y = b * (depth * .5 - .114);
        if (shabby) {
          const shim = a === b;
          box(x, y, shim ? .566 : .504, .115, .113, shim ? .921 : 1.008, "plywood", .012, .041, 0, a * .056);
          if (shim) {
            box(x + a * .04, y, .036, .218, .171, .072, "walnut", .013, .105);
            box(x + a * .02, y, .09, .165, .144, .055, "#ad4134", .01, -.173);
            box(x + a * .019, y, .267, .146, .13, .103, "tape", .01, .023, 0, a * .056);
          }
        } else {
          cyl(x, y, .493, .054, .978, wood, .085);
          for (const h of [.12, .772]) ball(x, y, h, .084, .084, .083, wood);
          cyl(x, y, .058, .066, .101, "brass");
        }
      }
      layer(.951, .119, .077, shabby ? "plywood" : wood);
    } else if (factory || natural || communal && heritage) {
      const beam = factory ? "iron" : natural ? "oak" : wood;
      for (const sign of sides) {
        const x = (width / 2 - .15) * sign;
        for (const b of sides) {
          rod(x, b * depth * .395, .047, x, -b * depth * .389, 1.018, .061, beam);
          box(x, b * depth * .395, .04, .168, .165, .081, factory ? "black" : beam, .016);
        }
        rod(x - .093, 0, .526, x + .093, 0, .526, .064, factory ? "#da8a1d" : "brass");
      }
      box(0, 0, .526, width - .265, .095, .111, beam);
      layer(.977, .097, .065, beam);
    } else {
      for (const x of span) {
        const r = Math.min(depth, width) * .32;
        if (imperial) {
          cyl(x, 0, .044, r, .088, "gold", r * .89);
          cyl(x, 0, .101, r * .9, .046, jade);
          for (let i = 0; i < 5; i++) {
            const a = Math.PI * 2 * i / 5;
            rod(x + .218 * Math.cos(a), .218 * Math.sin(a), .111,
              x + .284 * Math.cos(a + 2.52), .284 * Math.sin(a + 2.52), 1.034, .048, "gold", .064);
          }
          cyl(x, 0, .519, .129, .049, "glow");
          cyl(x, 0, .965, r * .78, .086, "gold", r);
        } else {
          const column = collection === "hospitality" ? apricot : patio ? "cream" : rim;
          cyl(x, 0, .045, r, .087, rim, r * .921);
          cyl(x, 0, .144, r * .723, .121, column, .111);
          cyl(x, 0, .563, .103, .78, column, .082);
          cyl(x, 0, .973, .12, .118, rim, r * .891);
        }
      }
    }
    if (shabby) {
      layer(1.018, .072, .014, "walnut");
      row(4, depth).forEach((v, i) =>
        box((i % 2 ? 1 : -1) * .022, v, 1.098, width - .047, depth / 4 - .011, .104,
          ["#b78e5c", "plywood", "#ae784b", "plywood"][i], .009));
      repair(-width * .323, depth * .304, top + .02, Math.min(width * .34, .411));
      repair(width * .271, -depth * .264, top + .02, .277);
      cyl(width * .175, depth * .143, top + .004, .115, .008, "#825730");
      cyl(width * .175, depth * .143, top + .008, .098, .008, "#bb8f62");
      for (const a of sides) {
        box(a * (width / 2 - .01), 0, 1.068, .065, .184, .202, "tape", .013, a * .025);
        for (const b of sides) cyl(a * (width / 2 - .103), b * (depth / 2 - .057), top + .007, .024, .014, "iron");
      }
      return;
    }
    layer(1.034, .073, .012, rim);
    if (natural) {
      row(5, depth).forEach((v, i) =>
        box([-.031, .051, -.042, .016, -.057][i], v, 1.101, width - .071,
          depth / 5 - .007, .098, i % 2 ? "oak" : "pine", .014));
      for (const a of sides) {
        box(width * a * .345, 0, top + .004, .055, depth * .973, .009, "copper", .002);
        for (const b of sides) cyl(width * a * .345, b * depth * .4, top + .011, .019, .013, "iron");
      }
      return;
    }
    if (factory) {
      layer(1.104, .092, 0, "iron");
      if (round) {
        layer(1.146, .016, .023, "#e89c2b", .006);
        layer(1.153, .012, .046, "#596469", .005);
        for (const a of sides) for (const b of sides)
          cyl(a * width * .275, b * width * .275, top + .013, .032, .024, "chrome");
        return;
      }
      layer(top, .015, .058, "#596469", .006);
      for (const a of sides) {
        box(0, a * (depth * .5 - .029), 1.152, width * .75, .052, .021, "#e89c2b", .006);
        for (const b of sides) cyl(a * (width * .5 - .064), b * (depth * .5 - .069), top + .013, .032, .024, "chrome");
      }
      return;
    }
    if (s.mesh && booth && imperial) {
      // The service surface is level with the other working tables.
      layer(1.09, .096, 0, finish, .042);
      layer(1.134, .012, .015, rim, .006);
      layer(1.144, .006, .043, finish, .003);
      layer(1.03, .026, -.002, "glow", .012);
      return;
    }
    layer(1.093, .109, 0, finish, .042);
    if (imperial || collection === "garnet") {
      layer(1.136, .032, .015, rim, .014);
      layer(1.153, .014, .053, finish, .005);
      layer(1.03, .026, -.002, imperial ? "glow" : "brass", .012);
    } else if (heritage && round) {
      // Circular tops have an inlaid rail instead of a square corner cap.
      cyl(0, 0, 1.148, width * .471, .016, "brass");
      cyl(0, 0, 1.155, width * .439, .015, finish);
    } else if (heritage) {
      for (const a of sides) for (const b of sides) {
        const x = a * (width * .5 - .066), y = b * (depth * .5 - .066);
        box(x - a * .033, y, 1.149, .159, .065, .024, "brass", .01);
        box(x, y - b * .033, 1.149, .065, .159, .024, "brass", .01);
        ball(x, y, 1.159, .023, .023, .014, "gold");
      }
    } else if (collection === "club") {
      box(0, 0, top, .499, .499, .022, "brass", .009);
    } else if (patio) {
      cyl(0, 0, 1.148, width * .454, .014, "cream");
      cyl(0, 0, 1.156, width * .431, .009, red);
    }
  }

  function light(x, y) {
    cyl(x, y, top + .041, .104, .061, "gold", .074);
    cyl(x, y, top + .179, .026, .233, "gold");
    ball(x, y, top + .316, .107, .107, .131, "glow");
    cyl(x, y, top + .428, .069, .029, "gold", .038);
  }

  function flowers(x, y) {
    cyl(x, y, top + .113, .083, .224, natural ? "#ad553a" : "teal", .113);
    cyl(x, y, top + .207, .122, .054, natural ? "#d68451" : "brass");
    for (let i = 0; i < 5; i++) {
      const phi = i * Math.PI * .4;
      const u = x + .091 * Math.cos(phi), v = y + .091 * Math.sin(phi);
      ball(u, v, top + .284, .109, .054, .05, i % 2 ? moss : "green", phi, 0, -.56);
      if (!communal) ball(u, v, top + .342, .053, .051, .052, i % 2 ? "#f1b838" : "#ff7354");
    }
  }

  function setting(x, y, angle) {
    s.mark("settings");
    group(x, y, 0, angle, () => {
      if (imperial) {
        cyl(0, 0, 1.175, .176, .026, "gold");
        cyl(0, 0, 1.202, .137, .036, "cream", .153);
        box(0, 0, 1.237, .097, .229, .037, jade, .011, -.35);
        box(0, 0, 1.259, .104, .047, .023, "gold", .009, -.35);
        cyl(.19, -.107, 1.237, .024, .157, "gold");
        cyl(.19, -.107, 1.351, .041, .111, "glass", .066);
      } else if (factory) {
        cyl(0, 0, 1.18, .154, .041, "steel", .173);
        box(0, 0, 1.214, .116, .188, .023, "#f4ac33", .009, .16);
      } else {
        cyl(0, 0, 1.17, .153, .032, "cream", .174);
        cyl(0, 0, 1.192, .116, .021, "white");
        box(.219, 0, 1.172, .073, .26, .038, patio || natural ? "cream" : apricot, .009);
      }
    });
  }

  function centerpiece() {
    s.mark("settings");
    if (imperial) {
      if (communal) {
        box(0, 0, 1.169, 3.94, .15, .02, jade, .009);
        for (const u of [-1.42, 0, 1.42]) light(u, 0);
      } else light(0, 0);
    } else if (natural || collection === "hospitality" || collection === "craftsman") {
      if (communal) for (const a of sides) flowers(a * 1.19, 0);
      else flowers(0, 0);
    } else if (shabby) {
      // Dented can and the surviving seasoning shaker.
      cyl(-.067, -.039, 1.238, .081, .176, "#a53d22", .075, 0, .059);
      cyl(-.067, -.046, 1.325, .074, .018, "steel");
      cyl(.09, -.039, 1.225, .053, .148, "cream", .043);
      ball(.09, -.039, 1.295, .051, .051, .034, "iron");
    } else if (factory) {
      for (const a of sides) {
        cyl(a * .073, 0, 1.257, .062, .188, a > 0 ? "#efb438" : red, .055);
        cyl(a * .073, 0, 1.386, .039, .075, "cream", .011);
      }
    } else if (patio) {
      cyl(0, 0, 1.283, .069, .241, "#fcb742", .09);
      rod(0, 0, 1.34, .071, .041, 1.569, .012, "cream");
      ball(-.056, .034, 1.409, .072, .023, .073, "#ffe167", .45);
    }
  }

  function bench(length, depth, seats, rightSide) {
    s.mark("bench");
    for(const u of row(seats,length*.95))s.anchor("bench",u,-.14);
    const classic = collection === "diner", lounge = collection === "lounge", garnet = collection === "garnet";
    const plush = garnet || imperial || collection === "craftsman";
    const fabric = imperial ? jade : garnet ? "#803235" : classic ? red : factory ? "#b86422" :
      natural ? moss : lounge ? "teal" : shabby ? (rightSide ? "#8f684a" : "#82917c") :
      collection === "craftsman" ? "#254f42" : "#cb4e3f";
    const base = classic || collection === "hospitality" ? "cream" : imperial ? jade :
      shabby ? "plywood" : factory ? "iron" : natural ? "pine" : "walnut";
    const trim = classic ? "chrome" : factory ? "steel" : imperial ? "gold" : shabby ? "walnut" : "brass";
    const high = imperial ? 1.821 : classic || garnet ? 1.553 : factory ? 1.278 : 1.476;
    const back = depth * .5 - .094;
    if (second) {
      // Two-level bolster, wing rails, and separate hardware for each seat.
      for (const u of row(seats, length * .946)) {
        const a = length / seats * .426;
        const h = high + (shabby && u < 0 ? .081 : .151);
        for (const sign of sides) {
          rod(u + sign * a * .757, back, high - .166, u + sign * a * .748, back, h, .035, trim);
          if (!shabby)
            ball(u + sign * a * .8, back + .079, h, .033, .034, .038, imperial ? "glow" : trim);
        }
        rod(u - a, back - .029, h, u + a, back - .029, h, .114, fabric);
        box(u, back + .098, 1.005, a * .674, .046, a * .674, trim, .02, 0, 0, Math.PI / 4);
        box(u, back + .129, 1.005, a * .493, .033, a * .493, fabric, .014, 0, 0, Math.PI / 4);
      }
      for (const a of sides) {
        box(a * (length * .5 - .061), 0, .767, .134, depth * .94, .366, base, .055);
        box(a * (length * .5 - .061), 0, .966, .147, depth * .959, .092, trim, .044);
      }
    }
    box(0, 0, .125, length * .941, depth * .872, .249, factory ? "iron" : "black", .044);
    box(0, 0, .336, length, depth * .98, .419, base, .066);
    box(0, 0, .188, length + .005, depth * .982, .058, trim);
    box(0, back, (high + .298) / 2, length * .991, .174, high - .298, base, .067);
    box(0, back, high, length * .994, .186, .086, trim, .042);
    box(0, back + .089, .59, length * .961, .024, .044, trim, .011);
    if (factory || natural || plush) {
      for (const u of row(seats * 3, length * .935)) {
        box(u, back + .096, (high + .58) / 2, factory ? .091 : .047, .044, high - .71,
          natural ? "oak" : factory ? "#555b5f" : trim, .015);
      }
    }
    if (shabby) {
      repair(length * .148, back + .1, 1.112, .428, true);
      box(-.321, back + .09, 1.065, .112, .052, .827, "oak", .012, 0, 0, -.457);
    }
    const segments = classic ? 8 : lounge ? 12 : factory ? 2 : seats;
    const width = length * .963 / segments;
    row(segments, length * .963).forEach((u, i) => {
      const patch = shabby && i === 1;
      const color = patch ? "#b47a3e" : fabric;
      box(u, -.107, .622, width - .005, depth - .177, .217, color, .086);
      box(u, back - .127, (high + .604) / 2, width - .005, .228, high - .547, fabric, .095, 0, -.07);
      if (plush) {
        for (const h of [.936, 1.175, 1.387]) for (const sign of sides) {
          const x = u + sign * width * (h === 1.175 ? .124 : .274);
          ball(x, back - .239 + .068 * (h - 1.11), h, .041, .031, .041, imperial ? "gold" : "walnut");
        }
      }
      if (imperial) ball(u, back - .095, high, width * .49, .116, .165, jade);
      if (patch) {
        repair(u, -.166, .747, .39);
        repair(u, back - .25, 1.17, .336, true);
      }
      if (natural) box(u, back - .228, .947, width * .67, .187, .485, i % 2 ? "cream" : "#c29654", .081, 0, -.19, .07);
    });
    if (shabby) {
      ball(-.396, -.191, .73, .157, .138, .009, "#725237");
      ball(-.261, -.033, .73, .07, .065, .009, "#876943");
      box(-.445, -depth * .495, .622, .199, .048, .089, "#e3c885", .019);
    }
    for (const a of sides) {
      const x = a * (length * .5 - .06);
      box(x, back, high * .572, .126, .189, high * .881, base, .045);
      box(x, back, high, .129, .198, .112, trim, .044);
      if (factory) for (const h of [.364, .638, 1.055]) ball(x, back + .091, h, .034, .024, .034, "chrome");
      if (imperial) {
        ball(x, back, high + .098, .073, .073, .087, "glow");
        box(x, .048, .783, .14, depth * .88, .36, jade, .066);
        box(x, .048, .957, .147, depth * .88, .067, "gold", .032);
      }
    }
    if (classic) {
      box(0, back + .086, 1.01, length * .897, .029, .381, red, .012);
      box(0, back + .105, 1.01, length * .898, .019, .064, "chrome", .008);
    }
  }

  if (standalone) {
    chair(0, 0, 0, .87, .855);
  } else if (n === 4) {
    // Six covers share one continuous top. Two pedestals support the
    // standard top and leave space for the middle diners' knees.
    group(0, second ? .592 : .616, 0, 0, () => bench(4.79, .694, 3, false));
    group(0, -.12, 0, 0, () => table(4.56, 1.16));
    for (const u of [-1.65, 0, 1.65]) chair(u, -.667, Math.PI, .862, .577);
  } else if (booth) {
    // The 3D five-seat booth has extended benches. Carry its tabletop all
    // the way out to the end seats and let the game set the live places.
    const fiveSeat = imperial && s.mesh;
    if (fiveSeat) table(1.88, 2.844);
    else table(1.496, 1.669);
    for (const a of sides) {
      const seats = imperial && a === 1 ? 3 : 2;
      group(a * 1.344, 0, 0, -a * quarter, () => bench(1.864, 1.121, seats, a === 1));
      if (!fiveSeat && n !== 3 && n !== 19 && !shabby) {
        for (const v of row(seats, 1.56)) setting(a * .492, v, -a * quarter);
      }
    }
    if (!fiveSeat) centerpiece();
  } else if (cafe) {
    const circular = [17, 49, 50, 51, 227].includes(n);
    table(.946, 1.076, circular);
    for (const a of sides) {
      const angle = -a * (imperial ? Math.PI / 3 : quarter);
      const x = -Math.sin(angle), y = Math.cos(angle);
      chair(x * .689, y * .689, angle, .676, .541, a === 1 ? 1 : 0);
      if (n > 17 && !shabby) setting(x * .256, y * .256, angle);
    }
    if (imperial) {
      chair(0, -.689, Math.PI, .676, .541);
      setting(0, -.256, Math.PI);
    }
    centerpiece();
  } else if (n === 2) {
    table(1.658, 1.734);
    for (const a of sides) for (const b of sides) chair(a * 1.146, b * .451, -a * quarter, .741, .621);
  } else if (n === 18) {
    table(1.592, 1.592);
    for (let i = 0; i < 4; i++) chair(-Math.sin(i * quarter) * 1.141, Math.cos(i * quarter) * 1.141, i * quarter, .81, .657);
  } else {
    const width = communal ? 4.591 : imperial ? 2.033 : 2.597;
    const offset = imperial && !communal ? -.252 : 0;
    group(offset, 0, 0, 0, () => {
      table(width, .969);
      for (const a of sides) {
        const count = !communal ? 2 : imperial ? 5 : a > 0 && (shabby || natural) ? 3 : 4;
        row(count, width - .065).forEach((u, i) => {
          const angle = a > 0 ? 0 : Math.PI;
          const wobble = shabby ? i % 2 ? -.083 : .069 : 0;
          chair(u, a * .682, angle + wobble, .728, .546, i + (a > 0 ? 0 : 1));
          if (!shabby) setting(u, a * .256, angle);
        });
      }
      centerpiece();
    });
    if (imperial && !communal) {
      chair(1.129, 0, -quarter, .727, .599);
      setting(.558, 0, -quarter);
    }
  }
}
