// The paper doll and its equipment use the same world-space landmarks. Front
// is -Y. Keep wrists, ears, feet and pocket fronts fixed for every uniform.
const sides = [-1, 1];
const people = [
  { skin: "#e5a171", cheek: "#c97554", hair: "#422523", locks: "#65392c", eye: "#5e3827" },
  { skin: "#955135", cheek: "#79372d", hair: "#231d24", locks: "#38272a", eye: "#331c16" },
  { skin: "#f3bf91", cheek: "#e78f72", hair: "#172033", locks: "#2b344b", eye: "#464130" },
  { skin: "#f5c7a1", cheek: "#d58c70", hair: "#83361f", locks: "#af5128", eye: "#35534f" },
];
const ink = "#242635", ivory = "#fff6dd", thread = "#d7c4ab";
const footX = .196, handX = .524;

function face(s, person) {
  const { ball, rod, box } = s;
  const { skin, cheek, hair, locks, eye } = people[person];
  // Rounded jaw, temples, nose and ears. The jaw narrows toward the neck.
  ball(0, 0, 2.705, .522, .475, .519, skin);
  ball(0, -.065, 2.512, .463, .418, .348, skin);
  for (const side of sides) {
    ball(side * .498, -.009, 2.548, .1, .082, .132, skin);
    ball(side * .528, -.072, 2.555, .044, .025, .071, cheek);
    const x = side * .203;
    // Dark outer lids, warm sclera, colored iris and paired catchlights.
    ball(x, -.414, 2.614, .103, .049, .116, hair, side * .29);
    ball(x, -.42, 2.601, .099, .049, .108, ivory, side * .29);
    ball(x - side * .011, -.451, 2.617, .076, .043, .101, eye, side * .27);
    ball(x - side * .011, -.468, 2.632, .056, .036, .082, "#171420");
    ball(x - side * .011 - .018, -.5, 2.673, .023, .012, .025, "white");
    ball(x - side * .011 + .029, -.498, 2.608, .009, .006, .011, "white");
    rod(side * .118, -.458, 2.785, side * .234, -.421, 2.817, .019, hair, .029);
    rod(side * .234, -.421, 2.817, side * .299, -.375, 2.798, .029, hair, .012);
    ball(side * .3, -.381, 2.475, .078, .018, .036, cheek, side * .58);
    if (person === 0 || person === 3) for (const i of [0, 1, 2]) {
      const u = .235 + .043 * i;
      ball(side * u, -.431 + .024 * i, 2.495 - (i % 2) * .021, .012, .008, .011, locks);
    }
  }
  ball(0, -.475, 2.522, .067, .053, .046, skin);
  for (const side of sides) {
    rod(0, -.46, 2.395, side * .068, -.449, 2.406, .016, "#632e2b");
    rod(side * .068, -.449, 2.406, side * .102, -.447, 2.435, .016, "#632e2b", .009);
  }
  // Hair is built all around the head so the back reads at both rear angles.
  ball(0, .152, 2.777, .542, .405, .492, hair);
  ball(0, .016, 2.975, .524, .468, .317, hair);
  for (const side of sides) {
    ball(side * .448, .01, 2.83, .104, .276, .263, hair);
    ball(side * .449, -.183, 2.751, .061, .104, .143, hair, side * .41);
  }
  switch (person) {
    case 0:
      // A high side part with a swept wave and tapered nape.
      for (let i = 0; i < 4; i++) {
        ball(-.258 + .116 * i, -.327, 3.014 + .036 * i, .234, .174, .142,
          i % 2 ? hair : locks, -.18, -.09, -.514);
      }
      ball(.339, -.239, 2.997, .176, .174, .129, locks, .477, .03, .414);
      for (const side of sides) for (let i = 0; i < 3; i++)
        ball(side * (.097 + .139 * i), .412 - .035 * i, 2.814, .103, .112, .273, i % 2 ? hair : locks, .575 * side, -.239);
      break;
    case 1:
      for (let i = 0; i < 16; i++) {
        const phi = i * Math.PI / 8;
        ball(Math.sin(phi) * .432, Math.cos(phi) * .387, 2.97 - .11 * Math.cos(phi),
          .157, .159, .159, i % 3 ? locks : hair);
      }
      for (let i = 0; i < 9; i++) {
        const phi = i * Math.PI * 2 / 9;
        ball(Math.sin(phi) * .275, Math.cos(phi) * .274, 3.163 + Math.sin(phi * 3) * .021,
          .185, .172, .166, i % 2 ? hair : locks);
      }
      ball(0, 0, 3.237, .214, .218, .132, locks);
      break;
    case 2:
      // Blunt fringe, rounded bob and contrasting hair clip.
      for (let i = -4; i <= 4; i++) {
        const phi = i * .383;
        ball(.445 * Math.sin(phi), .41 * Math.cos(phi) + .062, 2.6,
          .142, .153, .414, i % 3 ? hair : locks, -phi, -.078);
      }
      for (let i = -3; i <= 3; i++) {
        const phi = i * .254;
        ball(.49 * Math.sin(phi), -.39 * Math.cos(phi), 2.995 - Math.abs(i) * .017,
          .114, .124, .143, i % 2 ? hair : locks, phi, -.22);
      }
      box(-.388, -.351, 2.928, .163, .042, .053, "brass", .019, -.75, .157, -.153);
      break;
    case 3:
      // Copper waves tied high with a fabric ribbon.
      ball(0, .445, 3.082, .254, .171, .171, "#275e57");
      ball(0, .611, 2.917, .273, .249, .356, locks, 0, -.34);
      ball(0, .663, 2.589, .218, .197, .316, hair, 0, .304);
      ball(-.087, -.364, 3.034, .361, .142, .163, locks, -.16, -.07, -.345);
      ball(.307, -.282, 2.997, .191, .14, .146, hair, .549, 0, .452);
      for (const side of sides)
        ball(.162 * side, .487, 3.15, .142, .097, .091, "#4c9e8b", side * .221, 0, -side * .31);
      break;
  }
}

function hand(s, side, cover = null) {
  const { ball, rod } = s;
  const skin = people[s.person ?? 0].skin, color = cover || skin;
  const x = side * handX, size = cover ? 1.15 : 1;
  rod(x, -.155, 1.407, x, -.21, 1.245, .096 * size, color);
  ball(x, -.223, 1.207, .117 * size, .137 * size, .15 * size, color);
  for (let i = -1; i <= 1; i++)
    ball(x + .059 * i, -.277, 1.146 + side * i * .009, .05 * size, .078 * size, .082 * size, color);
  ball(x - side * .081, -.312, 1.243, .064 * size, .072 * size, .095 * size, color, side * .37);
}

function shoes(s, item = 0) {
  const { box, ball, rod } = s;
  const upper = item === 2 ? "#206866" : item === 1 ? "#3e4649" : "#56342b";
  const sole = item === 2 ? "#e0d8b8" : "#1c1f24";
  for (const side of sides) {
    const x = footX * side;
    s.mark(side>0?"Foot_L":"Foot_R");
    const extra = item ? .046 : 0;
    box(x, -.065, .064 + extra * .5, .307 + extra, .516 + extra, .122 + extra, sole, .051);
    ball(x, -.14, .156, .155 + extra / 2, .219 + extra, .111 + extra, upper);
    box(x, .039, .196, .28 + extra, .272 + extra, .211 + extra, upper, .076);
    if (item === 1) {
      box(x, -.112, .256, .336, .092, .086, "tape", .029, side * .075);
      box(x, .178, .213, .114, .063, .171, "tape", .025);
      for (const u of [-.101, 0, .101]) box(x + u, -.339, .064, .049, .061, .058, "#68706a", .012);
    } else if (item === 2) {
      box(x, .046, .343, .291, .272, .151, "#173849", .06);
      box(x, .044, .382, .304, .278, .05, "#82ded0", .022);
      for (const a of [-1, 0, 1]) rod(x - .091, -.12 + a * .055, .303, x + .091, -.119 + a * .055, .303, .015, ivory);
      rod(x + side * .159, -.171, .184, x + side * .155, .108, .266, .028, "#efbc4d");
      box(x, .201, .279, .065, .049, .196, "#efbc4d", .021);
    }
  }
}

export function character(s) {
  const { box, rod, ball, cyl, outfit, palette } = s;
  const person = s.person ?? 0;
  const { primary, secondary } = palette;
  const { skin } = people[person];
  const chef = outfit === "chef-coat", manager = outfit === "manager-jacket";
  const apron = outfit === "apron", utility = outfit === "utility";
  const shirt = apron || chef ? ivory : primary;
  const trim = chef ? primary : secondary;
  const pants = utility ? "#44535a" : manager ? "#282330" : "#303440";
  shoes(s);
  for (const side of sides) {
    const x = side * footX;
    const end=side>0?"_L":"_R";
    s.mark("Shin"+end);
    rod(x, .049, .161, x, 0, .648, .122, pants, .144);
    s.mark("Thigh"+end);
    rod(x, 0, .633, side * .164, 0, 1.18, .144, pants, .171);
    if (s.mesh) ball(x,0,.64,.144,.144,.118,pants);
    s.mark("Shin"+end);
    cyl(x, .039, .306, .138, .078, utility ? primary : "#242931");
    if (utility) {
      s.mark("Thigh"+end);
      box(x + side * .096, -.021, .811, .147, .302, .26, "#51666b", .039);
      box(x + side * .097, -.031, .884, .168, .307, .084, primary, .028);
      ball(x + side * .178, -.038, .88, .017, .029, .029, "brass");
    }
  }
  s.mark("Pelvis");
  box(0, .009, 1.102, .673, .425, .297, pants, .109);
  s.mark("Spine");
  box(0, .007, 1.56, .726, .467, .805, shirt, .15);
  box(0, .009, 1.832, .834, .487, .356, shirt, .146);
  cyl(0, 0, 2.095, .185, .388, skin);
  cyl(0, 0, 2.017, .252, .113, trim, .218);
  for (const side of sides) {
    const x = side * handX;
    const end=side>0?"_L":"_R";
    s.mark("UpperArm"+end);
    ball(side * .404, .01, 1.797, .174, .221, .213, shirt);
    rod(side * .413, .012, 1.837, x, -.074, 1.579, .166, shirt, .133);
    s.mark("Forearm"+end);
    if(s.mesh) ball(x,-.074,1.59,.13,.132,.135,shirt);
    rod(x, -.072, 1.622, x, -.176, 1.36, .129, manager || chef ? shirt : skin, .092);
    const cuff = manager || chef ? 1.411 : 1.594;
    const y = manager || chef ? -.156 : -.076;
    if(cuff>1.5)s.mark("UpperArm"+end);
    rod(x, y + .018, cuff + .034, x, y - .021, cuff - .047, cuff > 1.5 ? .146 : .119, trim);
    s.mark("Hand"+end);
    hand(s, side);
  }
  s.mark("Spine");
  if (apron) {
    box(0, -.25, 1.612, .548, .068, .547, primary, .027);
    s.mark("Apron");
    box(0, -.231, 1.11, .722, .104, .637, primary, .041);
    s.mark("Spine");
    box(0, .033, 1.372, .759, .576, .099, secondary, .041);
    s.mark("Apron");
    box(0, -.283, 1.093, .553, .067, .255, "#543629", .029);
    box(0, -.312, 1.207, .561, .029, .041, thread, .013);
    s.mark("Spine");
    for (const side of sides) {
      rod(side * .228, -.248, 1.841, side * .231, 0, 1.997, .044, "#77452e");
      rod(side * .226, .012, 1.997, -side * .25, .268, 1.413, .036, "#77452e");
      ball(side * .222, -.285, 1.819, .034, .021, .034, "brass");
      ball(side * .117, .315, 1.377, .126, .061, .068, trim, 0, 0, side * -.17);
      rod(0, .293, 1.366, side * .171, .282, 1.088, .045, trim);
    }
  } else if (chef) {
    box(0, .004, 1.25, .737, .476, .349, ivory, .075);
    box(-.031, -.23, 1.575, .449, .059, .722, ivory, .027);
    box(.187, -.262, 1.577, .019, .025, .709, primary, .008);
    for (const h of [1.293, 1.46, 1.627, 1.794]) for (const side of sides)
      ball(side * .119, -.266, h, .031, .024, .031, primary);
    for (const side of sides)
      rod(side * .175, -.157, 2.034, 0, -.27, 1.842, .062, primary, .032);
    ball(0, -.28, 1.848, .059, .045, .052, secondary);
    box(0, .24, 1.473, .561, .048, .08, primary, .019);
  } else if (manager) {
    box(0, 0, 1.216, .749, .493, .411, primary, .091);
    box(0, -.241, 1.792, .298, .052, .389, ivory, .026);
    box(0, -.281, 1.76, .087, .046, .352, secondary, .021);
    box(0, -.285, 1.931, .114, .064, .099, secondary, .027);
    for (const side of sides) {
      box(side * .157, -.273, 1.772, .128, .083, .476, primary, .034, 0, 0, side * .501);
      box(side * .209, -.246, 1.261, .197, .044, .046, secondary, .015);
    }
    for (const h of [1.208, 1.385, 1.562]) ball(0, -.255, h, .034, .024, .034, "gold");
    box(0, .25, 1.41, .549, .051, .067, primary, .017);
    for (const side of sides) ball(side * .225, .278, 1.41, .028, .022, .028, "brass");
  } else {
    box(0, 0, 1.266, .742, .485, .103, "#56352a", .03);
    box(0, -.258, 1.266, .162, .057, .094, "brass", .019);
    for (const side of sides) box(side * .128, -.216, 1.942, .221, .104, .153, ivory, .04, 0, 0, side * -.427);
    if (utility) {
      box(0, -.235, 1.627, .032, .03, .621, "steel", .009);
      for (const side of sides) {
        box(side * .184, -.226, 1.617, .209, .067, .227, primary, .018);
        box(side * .184, -.264, 1.698, .223, .041, .071, secondary, .019);
        ball(side * .184, -.283, 1.696, .022, .013, .022, "iron");
      }
      box(0, .255, 1.784, .686, .033, .085, trim, .014);
    } else {
      for (const h of [1.39, 1.547, 1.704]) ball(0, -.232, h, .026, .024, .026, "cream");
      for (const side of sides) ball(side * .076, -.273, 1.912, .089, .054, .066, secondary, 0, 0, side * -.233);
      ball(0, -.282, 1.912, .053, .055, .051, "brass");
      box(-.193, -.238, 1.666, .177, .057, .144, primary, .02);
      box(-.193, -.266, 1.726, .181, .032, .034, secondary, .014);
    }
  }
  s.mark("Head");
  face(s, person);
}

// A layer contains just the gear. Numbers are stable sequence numbers in the
// role item list. Consumables stay in the inventory and have no wearable art.
export function wearable(s, number) {
  const { box, ball, cyl, rod, group } = s;
  const sea = "#208d88", amber = "#f0ab35", blue = "#285d8a", scarlet = "#bc4036";
  const handMount = (side, fn) => {
    s.mark(side>0?"Hand_L":"Hand_R");
    group(side * .565, -.413, 1.145, side * .15, fn);
  };
  s.mark("Spine");
  const chest = (side, fn) => group(side * .188, -.324, 1.686, side * .085, fn);

  function pad(w, h, color, cover = false) {
    box(0, 0, 0, w, .106, h, color, .034);
    box(.009, -.052, -.004, w - .056, .037, h - .064, ivory, .012);
    if (cover) {
      box(0, -.089, 0, w - .009, .054, h - .01, color, .024);
      box(-w * .32, -.119, 0, .032, .018, h - .019, "brass", .007);
      box(.02, -.12, h * .118, w * .393, .028, h * .208, "#ddb465", .012);
      box(.02, -.135, h * .118, w * .328, .012, h * .14, color, .005);
    }
  }

  function tablet(host) {
    box(0, 0, 0, .486, .108, .637, host ? sea : ink, .048);
    box(0, -.05, .013, .428, .031, .543, "glass", .015);
    box(0, -.067, .222, .377, .012, .062, host ? ivory : sea, .005);
    ball(0, -.059, -.281, .024, .009, .018, "steel");
    if (host) {
      for (let i = 0; i < 3; i++) for (const side of sides)
        box(side * .1, -.067, .113 - .13 * i, .135, .015, .082, (i + side) % 3 ? "led" : amber, .007);
    } else {
      [.142, .192, .114, .226].forEach((h, i) =>
        box((i - 1.5) * .093, -.07, -.137 + h * .5, .059, .021, h, i === 3 ? amber : "led", .01));
      box(0, -.07, -.171, .361, .015, .018, "steel", .006);
    }
  }

  function clippedDevice(color, display, keys) {
    box(0, 0, 0, .221, .124, .319, color, .038);
    box(0, -.068, .077, .177, .022, .088, display, .009);
    box(0, .069, .014, .119, .088, .193, "steel", .022);
    if (keys)
      for (let i = 0; i < 3; i++) for (const u of [-1, 0, 1])
        box(.06 * u, -.069, -.009 - .053 * i, .039, .023, .029, i === 2 && u === 1 ? amber : ivory, .01);
    else for (const u of sides) ball(.049 * u, -.063, -.067, .031, .022, .033, u > 0 ? scarlet : ivory);
  }

  switch (number) {
    case 1:
    case 2:
      shoes(s, number);
      break;
    case 3: // Pocket flashlight, shared across all seven jobs.
      chest(1, () => {
        cyl(0, 0, -.023, .067, .313, "iron");
        cyl(0, 0, .102, .074, .086, amber, .098);
        cyl(0, 0, .153, .098, .057, "steel");
        cyl(0, 0, .184, .077, .019, "glow");
        box(0, .044, -.026, .094, .122, .189, "steel", .025);
        for (const h of [-.128, -.078]) cyl(0, 0, h, .071, .022, "#53656a");
        ball(0, -.066, 0, .029, .014, .028, amber);
      });
      break;
    case 4:
    case 17:
      handMount(-1, () => {
        const clipboard = number === 4;
        const w = clipboard ? .479 : .391, h = clipboard ? .671 : .504;
        pad(w, h, clipboard ? "#894226" : blue);
        if (clipboard) {
          box(0, -.089, h * .427, .226, .046, .112, "steel", .019);
          box(0, -.111, h * .459, .147, .032, .041, "iron", .014);
        } else {
          for (let i = -2; i <= 2; i++) box(i * .056, -.061, .221, .026, .096, .087, "chrome", .011);
          box(.205, 0, 0, .056, .084, .26, amber, .019);
        }
        for (let i = 0; i < 4; i++) {
          box(.036, -.078, h * (.205 - i * .129), w * .483, .013, .017, "#619b9e", .006);
          box(-w * .294, -.079, h * (.205 - i * .129), .042, .014, .043, i % 2 ? sea : amber, .006);
        }
      });
      break;
    case 5:
      s.mark("Head");
      // A radio earcup and boom stay clear of the wearer's eyes and mouth.
      for (let i = 0; i < 2; i++)
        rod(.55, -.088, 2.664, .499 - .039 * i, -.121, 2.949, .039, "iron");
      cyl(.565, -.044, 2.577, .157, .132, "black", .159, 0, 0, Math.PI / 2);
      cyl(.634, -.044, 2.577, .121, .049, "steel", .124, 0, 0, Math.PI / 2);
      cyl(.663, -.044, 2.577, .079, .028, "iron", .08, 0, 0, Math.PI / 2);
      ball(.669, -.084, 2.628, .023, .026, .026, "led");
      rod(.595, -.109, 2.551, .487, -.37, 2.408, .025, "iron");
      rod(.487, -.37, 2.408, .224, -.479, 2.382, .021, "steel");
      ball(.218, -.483, 2.382, .079, .048, .056, "black");
      break;
    case 6:
      handMount(1, () => {
        pad(.423, .529, sea);
        for (const side of sides) for (const row of [-1, 0, 1])
          box(.083 * side, -.08, row * .134, .113, .014, .102, row === side ? amber : "#74aaa5", .006);
        box(-.178, -.069, 0, .035, .062, .526, "brass", .011);
      });
      break;
    case 7:
      handMount(1, () => {
        for (const edge of [-1, 0, 1]) {
          const x = edge * .102, y = -.051 * edge;
          box(x, y, 0, .234, .036, .34, [sea, amber, scarlet][edge + 1], .015, 0, 0, edge * .254);
          ball(x + edge * .024, y - .023, .089, .04, .013, .039, ivory);
        }
        box(0, -.071, -.066, .329, .043, .082, "brass", .018);
      });
      break;
    case 10:
    case 13:
    case 40:
      handMount(-1, () => {
        const book = number === 10, host = number === 40;
        const w = book ? .473 : .416, h = book ? .638 : .547;
        pad(w, h, book ? "#733923" : host ? "#763555" : sea, true);
        if (host) {
          [amber, "cream", sea, scarlet].forEach((color, i) =>
            box(w * .501, -.071, .167 - i * .11, .067, .058, .072, color, .015));
        } else if (book) {
          box(w * .4, -.106, 0, .139, .084, .091, "#9e542c", .021);
          ball(w * .326, -.148, 0, .028, .013, .028, "gold");
          for (const a of sides) for (const b of sides)
            box(a * .206, -.125, b * .285, .054, .022, .053, "brass", .009);
        } else {
          box(.124, -.116, 0, .031, .035, h, amber, .012);
          box(.026, -.032, -h * .5, .043, .025, .099, scarlet, .012);
        }
      });
      break;
    case 11:
    case 41:
      handMount(number === 11 ? 1 : -1, () => tablet(number === 41));
      break;
    case 12:
      chest(1, () => clippedDevice("#34444c", "#98c7a5", true));
      break;
    case 16:
      chest(-1, () => {
        box(0, .04, -.048, .17, .081, .194, "#4a3231", .021);
        cyl(0, -.012, 0, .036, .371, blue);
        cyl(0, -.012, .144, .042, .114, "brass");
        cyl(0, -.012, .225, .021, .061, "steel");
        box(.035, -.046, .071, .026, .032, .181, "gold", .011);
      });
      break;
    case 18:
      handMount(1, () => {
        box(0, 0, .01, .166, .126, .409, "#98472e", .059);
        for (const side of sides) ball(0, -.058, .143 * side, .036, .025, .036, "brass");
        box(.073, -.064, .028, .076, .043, .251, "steel", .019);
        for (let i = 0; i < 4; i++) rod(-.117, -.03, .082 - i * .059, -.048, -.038, .059 - i * .059, .018, "chrome");
      });
      break;
    case 19:
      handMount(1, () => {
        group(.163, .013, -.097, .42, () => {
          for (const [y, r, h, material] of [[.035, .414, .099, "walnut"], [-.018, .371, .035, "brass"], [-.039, .341, .033, "#c18442"]])
            cyl(0, y, 0, r, h, material, r, 0, Math.PI / 2);
        });
      });
      break;
    case 22:
      handMount(-1, () => {
        cyl(0, -.035, -.044, .082, .382, sea);
        for (const h of [-.226, .114]) cyl(0, -.035, h, .088, .065, "steel");
        rod(0, -.031, .13, -.163, -.066, .291, .049, "chrome");
        rod(-.163, -.066, .291, -.293, -.105, .256, .075, "iron", .134);
        rod(-.293, -.105, .256, -.332, -.116, .246, .131, "steel");
        rod(.029, -.04, .097, .121, -.048, -.121, .027, "chrome");
        rod(0, -.035, -.216, -.033, -.031, -.391, .052, "black");
      });
      break;
    case 23:
      handMount(-1, () => {
        cyl(0, -.025, -.107, .071, .38, "#ee913b");
        cyl(0, -.025, .065, .084, .072, sea);
        rod(0, -.025, .091, 0, -.025, .357, .044, "steel");
        for (let i = 0; i < 6; i++) {
          const a = i * .59, b = a + .59;
          rod(-.125 + Math.cos(a) * .125, -.025, .357 + Math.sin(a) * .125,
            -.125 + Math.cos(b) * .125, -.025, .357 + Math.sin(b) * .125, .043, sea);
        }
      });
      break;
    case 24:
      chest(-1, () => {
        clippedDevice("#298ea1", "led", false);
        cyl(0, -.014, .2, .068, .128, "cream", .053);
        cyl(0, -.014, .259, .053, .029, "steel");
      });
      break;
    case 25:
    case 37:
      for (const side of number === 25 ? sides : [1]) {
        s.mark(side>0?"Hand_L":"Hand_R");
        const x = side * handX, rubber = number === 25;
        hand(s, side, rubber ? "#e68a30" : "steel");
        if (rubber) {
          s.mark(side>0?"Forearm_L":"Forearm_R");
          rod(x, -.19, 1.27, x, -.093, 1.584, .122, "#e68a30", .158);
          rod(x, -.107, 1.531, x, -.076, 1.61, .173, sea, .175);
          for (let i = 0; i < 3; i++) rod(x, -.173 + i * .012, 1.321 + .041 * i, x, -.167 + i * .012, 1.341 + .041 * i, .144, "#ffc354");
        } else {
          cyl(x, -.158, 1.358, .138, .123, "#386163");
          box(x, -.296, 1.36, .138, .053, .08, "#e96539", .022);
          for (let i = -2; i <= 2; i++)
            box(x + i * .034, -.372, 1.181, .015, .022, .134, "chrome", .006, 0, 0, .31);
        }
      }
      break;
    case 28:
      // The chef carries a closed leather roll with a visible riveted handle.
      handMount(-1, () => {
        box(0, 0, -.154, .226, .123, .567, "#663825", .046);
        box(0, -.055, .016, .231, .049, .08, "brass", .022);
        box(-.041, 0, .258, .106, .116, .31, "iron", .04);
        box(-.041, 0, .104, .141, .136, .064, "steel", .018);
        for (const h of [.177, .265, .353]) ball(-.041, -.058, h, .021, .012, .021, "brass");
        for (const a of sides) box(.087 * a, -.057, -.182, .013, .015, .411, thread, .005);
      });
      break;
    case 29:
      handMount(1, () => {
        box(0, 0, .012, .148, .121, .413, scarlet, .057);
        box(0, -.06, .058, .118, .032, .104, "glass", .015);
        ball(0, -.069, -.087, .033, .023, .032, "cream");
        rod(.044, -.019, .166, .172, -.01, .477, .015, "chrome");
        ball(.044, -.019, .166, .049, .057, .049, "steel");
      });
      break;
    case 30:
      handMount(1, () => {
        for (const side of sides) {
          rod(side * .013, .015, -.221, side * .071, -.03, .253, .027, "steel");
          rod(side * .071, -.03, .253, .081 + side * .04, -.041, .357, .021, "chrome", .012);
        }
        box(0, 0, -.103, .111, .099, .164, sea, .036);
      });
      break;
    case 31:
      chest(0, () => {
        box(0, .026, -.069, .399, .108, .216, "#774325", .04);
        for (let i = -1; i <= 1; i++) {
          rod(i * .111, 0, -.014, i * .129, -.027, .174, .017, "chrome");
          ball(i * .129, -.03, .172, .049, .026, .071, "steel");
        }
        box(0, -.046, -.059, .394, .049, .088, "#c38a48", .021);
        ball(0, -.077, -.059, .031, .014, .031, "brass");
      });
      break;
    case 34:
      handMount(-1, () => {
        box(0, 0, -.09, .115, .1, .41, "#9e532b", .041);
        rod(0, 0, .104, -.061, 0, .226, .041, "steel");
        box(-.097, 0, .372, .274, .054, .351, "steel", .026, 0, 0, -.152);
        for (let i = -1; i <= 1; i++) box(-.097 + i * .066, -.024, .372, .029, .023, .243, "iron", .011, 0, 0, -.152);
      });
      break;
    case 35:
      chest(-1, () => {
        clippedDevice("#df7038", "glass", false);
        for (const side of sides) for (const sideY of sides)
          box(side * .042, -.082, .077 + sideY * .019, .051, .016, .015, "led", .005);
      });
      break;
    case 36:
      group(.087, -.387, 1.171, 0, () => {
        box(0, .06, -.019, .454, .148, .212, "#583029", .049);
        for (const i of [-1, 0, 1]) {
          cyl(i * .137, -.018, .069, .062, .249, [scarlet, amber, sea][i + 1]);
          cyl(i * .137, -.018, .227, .041, .084, "cream", .016);
        }
        box(0, -.072, -.012, .443, .054, .149, "#85542f", .026);
        for (const side of sides) ball(side * .17, -.103, -.006, .023, .011, .023, "brass");
      });
      break;
    case 42:
      handMount(1, () => {
        cyl(0, 0, -.071, .052, .362, "brass", .071);
        box(0, 0, .158, .135, .054, .186, "gold", .023);
        box(0, 0, .255, .189, .062, .037, "brass", .015);
        for (const h of [-.217, -.163]) cyl(0, 0, h, .061, .026, "walnut");
      });
      break;
    case 43:
      for (const side of sides) {
        const x = side * .315;
        rod(x, -.008, 1.991, x, -.285, 1.829, .061, "#304448");
        rod(x, -.283, 1.84, x, -.319, 1.218, .044, "#304448");
        rod(x, -.007, 1.992, x, .284, 1.859, .061, "#304448");
        rod(x, .277, 1.861, side * .188, .301, 1.354, .043, "#304448");
        box(x, -.32, 1.388, .122, .083, .143, amber, .026);
        box(x, -.364, 1.391, .068, .023, .073, "iron", .011);
      }
      box(0, .398, 1.215, .782, .341, .379, sea, .056);
      box(0, .398, 1.393, .817, .389, .084, "#275052", .028);
      box(0, .398, 1.437, .689, .259, .015, "#1a393a", .007);
      box(0, -.314, 1.222, .673, .079, .089, "#304448", .028);
      box(0, -.347, 1.219, .151, .056, .122, "brass", .026);
      break;
    default:
      throw new Error("No paper-doll layer for item " + number);
  }
}
