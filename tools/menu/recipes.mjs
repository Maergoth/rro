// Authoring rows. Dollar amounts are in cents. Each family names an
// existing board, then the item supplies its own timing and modifiers.
const rows=text=>text.trim().split("\n").map(row=>row.trim().split("|"));

// id | label | board | protein | family | supplement | ingredient cost |
// weight | stage seconds | recommended side | add-on group
export const mains=rows(`
house|House burger|house|beef|Burger|0|480|70|480|fries|burger
special|Butter-basted steak|special|beef|Steak|800|895|22|480,60|potatoes|steak
tasting|Onion steak duo|tasting|beef|Steak|2500|1350|8|420,60,90|vegetables|steak
smash|Double smash burger|house|beef|Burger|400|570|36|305|shoestring|burger
smokehouse|Smokehouse burger|special|beef|Burger|650|750|24|415,65|sweet-fries|burger
mushroom-swiss|Mushroom Swiss burger|special|beef|Burger|550|650|28|370,70|fries|burger
green-chile|Green chile burger|house|beef|Burger|350|595|32|400|corn|burger
patty-melt|Rye patty melt|tasting|beef|Sandwich|600|610|19|310,60,75|slaw|melt
pepper-steak|Peppercorn steak|special|beef|Steak|1300|990|18|470,60|baked-potato|steak
strip|New York strip|house|beef|Steak|1600|1180|16|480|wedges|steak
ribeye|Garlic ribeye|special|beef|Steak|2100|1290|12|490,60|baked-potato|steak
filet|Filet with pearl onions|tasting|beef|Steak|2700|1490|7|430,75,80|asparagus|steak
flat-iron|Flat iron steak|house|beef|Steak|900|920|23|370|rice|steak
skirt|Chimichurri skirt steak|special|beef|Steak|1100|960|19|295,45|black-beans|steak
short-rib|Glazed short rib|special|beef|Steak|1450|1090|17|395,85|mash|steak
beef-skewers|Beef and onion skewers|tasting|beef|Skewer|750|815|22|300,45,65|pilaf|skewer
steak-sandwich|Steak sandwich|tasting|beef|Sandwich|650|725|25|295,40,65|salad|melt
chicken-club|Chicken club|house|chicken|Sandwich|150|530|41|440|fries|melt
chicken-skillet|Lemon chicken skillet|special|chicken|Chicken|475|605|32|500,65|rice|chicken
chicken-quarters|Barbecue chicken quarters|special|chicken|Chicken|500|570|26|565,70|corn|chicken
chicken-fajitas|Chicken fajitas|tasting|chicken|Chicken|650|650|26|345,55,95|black-beans|fajita
jerk-chicken|Jerk chicken|house|chicken|Chicken|575|605|26|480|coconut-rice|chicken
chicken-kebab|Chicken kebab|special|chicken|Skewer|400|560|31|390,50|pilaf|skewer
chicken-burger|Grilled chicken burger|house|chicken|Burger|200|510|42|465|slaw|burger
chicken-and-onions|Honey chicken and onions|tasting|chicken|Chicken|700|640|20|440,65,75|peas|chicken
pork-chop|Bone-in pork chop|house|pork|Pork|650|675|23|465|mash|steak
pork-apple|Apple-glazed pork chop|special|pork|Pork|875|790|17|460,80|cabbage|steak
pork-medallions|Pork medallions and shallots|tasting|pork|Pork|950|850|15|365,55,80|potatoes|steak
ham-steak|Maple ham steak|special|pork|Pork|350|575|28|295,55|biscuits|steak
pork-skewers|Pineapple pork skewers|special|pork|Skewer|625|660|24|345,60|coconut-rice|skewer
lamb-chops|Rosemary lamb chops|special|lamb|Lamb|1750|1120|15|390,65|potatoes|steak
lamb-burger|Minted lamb burger|house|lamb|Burger|750|790|20|390|cucumber|burger
lamb-kebab|Lamb kebab with onions|tasting|lamb|Skewer|1200|930|19|345,55,55|pilaf|skewer
salmon|Cedar salmon|house|fish|Fish|950|910|24|355|vegetables|fish
salmon-honey|Honey mustard salmon|special|fish|Fish|1200|985|20|330,60|asparagus|fish
tuna|Sesame tuna steak|house|fish|Fish|1650|1120|15|245|cucumber|fish
swordfish|Lemon swordfish|special|fish|Fish|1450|1010|16|365,50|pilaf|fish
trout|Trout with browned butter|special|fish|Fish|1150|960|17|300,70|green-beans|fish
fish-sandwich|Blackened fish sandwich|house|fish|Sandwich|375|620|32|280|slaw|melt
shrimp|Garlic shrimp skewers|special|seafood|Skewer|950|845|22|210,50|rice|fish
scallops|Seared scallops with leeks|tasting|seafood|Seafood|2050|1190|10|195,45,80|risotto|fish
lobster-tail|Butter-poached lobster tail|special|seafood|Seafood|3200|1760|5|375,110|baked-potato|fish
portobello|Portobello burger|house|plant|Burger|0|420|38|295|salad|burger
cauliflower|Cauliflower steak|special|plant|Vegetable|275|475|24|325,50|wild-rice|vegetable
tofu|Ginger glazed tofu|special|plant|Vegetable|125|425|31|270,55|rice|vegetable
bean-burger|Black bean burger|house|plant|Burger|0|395|36|275|sweet-fries|burger
veg-fajitas|Garden fajitas|tasting|plant|Vegetable|325|480|23|265,45,85|black-beans|fajita
eggplant|Miso eggplant|special|plant|Vegetable|300|470|22|335,45|rice|vegetable
halloumi|Halloumi and onion skewers|tasting|plant|Skewer|500|555|18|210,35,75|cucumber|skewer
`);

// id | label | board | family | supplement | ingredient cost | weight | add-ons
export const sides=rows(`
fries|Fries|fries|Potato|0|82|42|fries
salad|Side salad|salad|Greens|0|95|26|salad
potatoes|Roasted potatoes|potatoes|Potato|0|88|23|potato
vegetables|Seasonal vegetables|vegetables|Vegetable|0|110|21|vegetable
baked-potato|Baked potato|potatoes|Potato|0|103|24|loaded
sweet-potato|Baked sweet potato|potatoes|Potato|100|125|15|sweet
wedges|Potato wedges|fries|Potato|0|85|24|fries
shoestring|Shoestring fries|fries|Potato|0|83|27|fries
sweet-fries|Sweet potato fries|fries|Potato|150|136|20|fries
mash|Mashed potatoes|potatoes|Potato|0|95|24|mash
gratin|Potato gratin|potatoes|Potato|250|182|10|potato
onion-rings|Onion rings|fries|Crispy|150|148|20|fries
fried-pickles|Fried pickles|fries|Crispy|100|111|14|fries
corn|Corn on the cob|vegetables|Vegetable|0|101|23|corn
asparagus|Charred asparagus|vegetables|Vegetable|300|223|12|vegetable
green-beans|Green beans|vegetables|Vegetable|0|118|19|vegetable
brussels|Roasted Brussels sprouts|vegetables|Vegetable|175|149|14|vegetable
peas|Minted peas|vegetables|Vegetable|0|86|15|vegetable
cabbage|Braised cabbage|vegetables|Vegetable|0|86|16|vegetable
slaw|Creamy coleslaw|salad|Greens|0|82|28|plain
cucumber|Cucumber salad|salad|Greens|0|105|19|salad
caesar-side|Side Caesar|salad|Greens|125|139|21|salad
fruit|Fresh fruit cup|salad|Fruit|125|129|18|fruit
rice|Steamed rice|potatoes|Rice|0|62|25|rice
wild-rice|Wild rice|potatoes|Rice|100|96|16|rice
coconut-rice|Coconut rice|potatoes|Rice|150|121|16|rice
pilaf|Rice pilaf|potatoes|Rice|0|92|24|rice
risotto|Parmesan risotto|potatoes|Rice|300|202|11|rice
black-beans|Black beans|vegetables|Beans|0|78|19|beans
mac|Mac and cheese|potatoes|Pasta|200|157|23|pasta
biscuits|Buttermilk biscuits|potatoes|Bread|0|82|17|bread
cornbread|Skillet cornbread|potatoes|Bread|0|80|17|bread
garlic-toast|Garlic toast|potatoes|Bread|0|69|23|bread
`);

// id | label | board | family | price | ingredient cost | weight | temperature | add-ons
export const starters=rows(`
tomato|Grilled tomato|tomato|Hot starter|500|145|24|warm|vegetable
garden|Garden salad|garden|Cold starter|600|177|30|cool|salad
wedge|Blue cheese wedge|garden|Cold starter|850|255|14|cool|salad
caprese|Tomato and mozzarella|garden|Cold starter|950|318|16|cool|vegetable
beet|Beet and goat cheese salad|garden|Cold starter|950|301|12|cool|salad
shrimp-cocktail|Shrimp cocktail|garden|Cold starter|1400|524|10|cool|fish
smoked-fish|Smoked trout toast|garden|Cold starter|1250|438|12|cool|fish
hummus|Hummus and flatbread|garden|Cold starter|800|206|20|cool|vegetable
melon|Melon and ham|garden|Cold starter|1100|355|11|cool|plain
bruschetta|Tomato bruschetta|garden|Cold starter|750|204|24|cool|vegetable
leek-soup|Chilled leek soup|garden|Cold starter|700|165|14|cool|soup
gazpacho|Gazpacho|garden|Cold starter|675|155|18|cool|soup
zucchini|Grilled zucchini|tomato|Hot starter|600|156|22|warm|vegetable
peppers|Blistered peppers|tomato|Hot starter|725|214|19|warm|vegetable
cheese-toast|Grilled cheese toast|tomato|Hot starter|650|202|22|warm|bread
pineapple|Charred pineapple|tomato|Hot starter|600|161|15|warm|fruit
stuffed-mushrooms|Stuffed mushrooms|tomato|Hot starter|850|266|16|warm|potato
`);

export const desserts=rows(`
cake|Chocolate cake|cake|Cake|800|236|29|cake|cake
sundae|Berry sundae|sundae|Ice cream|700|202|28|frozen|icecream
apple-pie|Apple pie|cake|Pie|775|220|26|pie|pie
pecan-pie|Pecan pie|cake|Pie|850|274|20|pie|pie
lime-pie|Key lime pie|cake|Pie|800|235|22|cool|cake
lemon-tart|Lemon tart|cake|Tart|925|300|16|cool|cake
cheesecake|Vanilla cheesecake|cake|Cake|950|297|22|cool|cake
carrot-cake|Carrot cake|cake|Cake|750|240|18|cool|cake
brownie|Fudge brownie|cake|Chocolate|700|195|24|pie|pie
bread-pudding|Bread pudding|cake|Pudding|725|176|19|pie|pie
rice-pudding|Cinnamon rice pudding|cake|Pudding|625|145|18|cake|sweet
mousse|Dark chocolate mousse|sundae|Pudding|900|291|17|cool|cake
banana-split|Banana split|sundae|Ice cream|1000|326|13|frozen|icecream
vanilla-scoop|Vanilla ice cream|sundae|Ice cream|425|126|27|frozen|icecream
lemon-sorbet|Lemon sorbet|sundae|Ice cream|525|155|18|frozen|fruit
peaches|Peaches and cream|sundae|Fruit|675|215|15|cool|fruit
waffle|Caramel waffle|cake|Pastry|950|285|17|pie|pie
churros|Cinnamon churros|cake|Pastry|700|185|18|pie|pie
`);

// Each pour has its own ingredient and amount. The same ordered slots
// can be used by the existing one, two and three-pour challenges.
export const drinks=rows(`
orange|Orange fizz|orange|Fountain|400|92|14|cold|citrus|Orange:120,Vanilla:40,Soda:160
berry|Berry cooler|berry|Cooler|600|168|8|cold|citrus|Berry:60,Cranberry:80,Iced tea:100
lime|Lime soda|lime|Fountain|200|68|20|cold|citrus|Lime:50,Soda:300
soda|Plain soda|soda|Fountain|0|40|55|cold|citrus|Soda:300
sunset|Sunset cocktail|sunset|Cocktail|1200|340|3|cold|citrus|Rum:45,Pineapple:90,Grenadine:15
water|Still water|soda|Water|0|12|48|water|water|Water:300
sparkling|Sparkling water|soda|Water|100|42|31|water|water|Sparkling water:300
cola|Cola|soda|Fountain|150|43|40|cold|citrus|Cola:300
diet-cola|Diet cola|soda|Fountain|150|46|27|cold|citrus|Diet cola:300
root-beer|Root beer|soda|Fountain|200|52|19|cold|plain|Root beer:300
ginger-ale|Ginger ale|soda|Fountain|175|47|20|cold|citrus|Ginger ale:300
cherry-cola|Cherry cola|lime|Fountain|275|65|17|cold|citrus|Cherry syrup:20,Cola:280
vanilla-cola|Vanilla cola|lime|Fountain|275|72|14|cold|plain|Vanilla:20,Cola:280
lemonade|Lemonade|soda|Juice|225|70|26|cold|citrus|Lemonade:300
pink-lemonade|Raspberry lemonade|lime|Juice|375|108|19|cold|citrus|Raspberry:45,Lemonade:255
orange-juice|Orange juice|soda|Juice|275|88|23|water|plain|Orange juice:240
apple-juice|Apple juice|soda|Juice|225|68|21|water|plain|Apple juice:240
peach-tea|Peach tea|lime|Tea|350|91|20|cold|citrus|Peach:45,Iced tea:250
iced-tea|Iced tea|soda|Tea|100|34|34|cold|tea|Iced tea:310
half-and-half|Tea and lemonade|lime|Tea|300|74|19|cold|citrus|Iced tea:150,Lemonade:150
black-tea|Black tea|soda|Tea|150|38|20|tea|tea|Tea:240
mint-tea|Mint tea|soda|Tea|225|59|18|tea|tea|Mint tea:240
coffee|House coffee|soda|Coffee|150|48|35|coffee|coffee|Coffee:230
espresso|Espresso|soda|Coffee|225|54|18|hot|coffee|Espresso:45
latte|Vanilla latte|berry|Coffee|525|144|16|coffee|coffee|Vanilla:20,Espresso:45,Milk:180
mocha|Mocha|orange|Coffee|550|153|17|coffee|mocha|Chocolate:25,Espresso:45,Milk:170
cold-brew|Cold brew|soda|Coffee|450|118|16|cold|coffee|Cold brew:270
hot-cocoa|Cocoa|lime|Chocolate|375|101|16|hot|mocha|Chocolate:35,Milk:220
vanilla-shake|Vanilla shake|lime|Shake|650|192|17|frozen|shake|Vanilla:40,Shake mix:265
chocolate-shake|Chocolate shake|lime|Shake|650|201|16|frozen|shake|Chocolate:40,Shake mix:265
berry-shake|Strawberry shake|lime|Shake|700|225|12|frozen|shake|Strawberry:55,Shake mix:255
banana-shake|Banana caramel shake|orange|Shake|775|247|10|frozen|shake|Banana:50,Caramel:20,Shake mix:230
ginger-spark|Ginger pear sparkler|orange|Cooler|650|175|9|cold|water|Ginger:25,Pear:100,Sparkling water:155
melon-cooler|Watermelon cooler|berry|Cooler|500|156|13|cold|water|Watermelon:100,Lime:25,Sparkling water:145
sunrise|Pineapple sunrise|sunset|Cooler|700|164|8|cold|citrus|Pineapple:135,Orange juice:105,Grenadine:15
hibiscus|Hibiscus spritz|berry|Cooler|625|144|12|cold|citrus|Hibiscus:45,Cranberry:90,Sparkling water:125
lager|Draft lager|soda|Beer|575|192|13|beer|plain|Lager:355
amber-ale|Amber ale|soda|Beer|675|215|9|beer|plain|Amber ale:355
red-wine|House red|soda|Wine|825|264|9|wine|plain|Red wine:150
white-wine|House white|soda|Wine|825|267|9|cool|plain|White wine:150
rum-cola|Rum and cola|lime|Cocktail|950|281|6|cold|citrus|Rum:45,Cola:165
peach-bellini|Peach bellini|lime|Cocktail|1150|340|5|cold|plain|Peach:50,Sparkling wine:125
citrus-sour|Citrus sour|sunset|Cocktail|1300|377|4|cold|citrus|Whiskey:45,Lemon:35,Syrup:20
ginger-mule|Ginger mule|sunset|Cocktail|1250|345|5|cold|water|Vodka:45,Lime:25,Ginger beer:155
island|Island punch|sunset|Cocktail|1450|422|3|cold|citrus|Rum:55,Mango:110,Grenadine:15
`);

export const temperatureGroups={
  full:"rare medium-rare medium medium-well well-done",
  cooked:"medium medium-well well-done",warm:"warm hot",hot:"warm hot extra-hot",
  water:"iced chilled ambient",cold:"iced chilled",cool:"chilled ambient",
  beer:"chilled ambient",wine:"ambient chilled",tea:"iced warm hot",coffee:"iced warm hot extra-hot",
  frozen:"frozen soft",cake:"chilled ambient warm",pie:"warm hot ambient",fixed:""
};

// Minimum is always zero. Distinct extras, each paid at most once.
export const groups={
  plain:[0,""],loaded:[3,"butter sour-cream cheddar bacon chives broccoli chili"],
  potato:[2,"butter parmesan chives"],sweet:[2,"butter cinnamon honey"],mash:[2,"gravy butter chives"],
  fries:[2,"cheddar bacon chili garlic"],corn:[2,"butter lime-zest chili-flakes"],
  salad:[2,"croutons parmesan bacon cucumber-dice"],vegetable:[2,"garlic parmesan olive-oil"],
  fruit:[1,"mint honey"],rice:[1,"butter scallions"],beans:[2,"cheddar scallions sour-cream"],
  pasta:[2,"bacon breadcrumbs chili-flakes"],bread:[1,"butter honey"],soup:[1,"cream croutons"],
  burger:[2,"cheddar bacon pickle onion mushroom"],melt:[2,"cheddar bacon onion"],
  steak:[2,"garlic-butter mushroom peppercorn"],skewer:[1,"salsa scallions"],
  chicken:[2,"garlic-butter peppercorn mushroom"],fish:[1,"lemon-wedge garlic-butter"],
  fajita:[2,"salsa sour-cream cheddar"],icecream:[3,"sprinkles cherry fudge caramel"],
  cake:[1,"whipped-cream berries"],pie:[2,"whipped-cream scoop caramel"],
  shake:[2,"whipped-cream sprinkles cherry"],coffee:[2,"cream sugar cinnamon"],
  mocha:[2,"whipped-cream cinnamon caramel"],tea:[2,"sugar honey lemon-wedge"],
  citrus:[1,"lemon-wedge lime-wedge cherry"],water:[1,"lemon-wedge lime-wedge mint"]
};
export const toppings=rows(`
butter|Butter|0|13
sour-cream|Sour cream|50|21
cheddar|Cheddar|75|31
bacon|Bacon|125|58
chives|Chives|0|9
broccoli|Broccoli|75|24
chili|Chili|150|65
parmesan|Parmesan|75|29
cinnamon|Cinnamon|0|3
honey|Honey|25|12
gravy|Gravy|50|19
garlic|Garlic|0|9
lime-zest|Lime zest|0|6
chili-flakes|Chili flakes|0|4
croutons|Croutons|25|11
cucumber-dice|Diced cucumber|25|9
olive-oil|Olive oil|0|8
mint|Mint|0|8
scallions|Scallions|0|8
breadcrumbs|Toasted crumbs|25|7
cream|Cream|0|13
pickle|Pickles|0|11
onion|Red onion|0|12
mushroom|Sautéed mushrooms|100|42
garlic-butter|Garlic butter|50|18
peppercorn|Peppercorn sauce|75|35
salsa|Salsa|50|22
lemon-wedge|A lemon wedge|0|9
lime-wedge|A lime wedge|0|10
sprinkles|Sprinkles|25|5
cherry|A cherry|25|12
fudge|Hot fudge|75|24
caramel|Caramel|50|18
whipped-cream|Whipped cream|50|13
berries|Fresh berries|125|59
scoop|A scoop of vanilla|150|48
sugar|Sugar|0|3
`);
