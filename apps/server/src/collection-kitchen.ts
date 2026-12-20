// The room grants bonuses by category. Matching a set adds no extra bonus.
export const kitchen = [
  ["harbor-counter","Harbor counter",2,1,125,"dexterity",0.1,"Kitchen","counter","coffee-table","harbor"],
  ["harbor-sink","Harbor sink",2,1,235,"dexterity",0.2,"Kitchen","counter-sink","sink","harbor"],
  ["harbor-island","Harbor island",3,2,310,"stamina",0.2,"Kitchen","island","table-two","harbor"],
  ["harbor-trunk","Harbor trunk",2,1,130,"luck",0.1,"Living","coffee-table","coffee-table","harbor"],

  ["orchard-counter","Orchard counter",2,1,115,"dexterity",0.1,"Kitchen","counter","coffee-table","orchard"],
  ["orchard-sink","Orchard sink",2,1,255,"dexterity",0.2,"Kitchen","counter-sink","sink","orchard"],
  ["orchard-island","Orchard island",3,2,340,"stamina",0.2,"Kitchen","island","table-two","orchard"],
  ["orchard-trestle","Orchard trestle",4,2,245,"charisma",0.2,"Dining","table-two","table-two","orchard"],

  ["metro-counter","Metro counter",2,1,140,"dexterity",0.1,"Kitchen","counter","coffee-table","metro"],
  ["metro-sink","Metro sink",2,1,250,"dexterity",0.2,"Kitchen","counter-sink","sink","metro"],
  ["metro-vanity","Metro vanity",2,1,260,"charisma",0.2,"Bath & laundry","vanity","sink","metro"],
  ["metro-oval","Metro oval table",3,2,190,"charisma",0.2,"Dining","table-two","table-two","metro"],

  ["foundry-counter","Foundry counter",2,1,165,"dexterity",0.1,"Kitchen","counter","coffee-table","foundry"],
  ["foundry-sink","Foundry sink",3,1,290,"dexterity",0.2,"Kitchen","counter-sink","sink","foundry"],
  ["foundry-island","Foundry island",3,2,365,"stamina",0.2,"Kitchen","island","table-two","foundry"],
  ["foundry-trolley","Foundry trolley",3,1,155,"luck",0.1,"Living","coffee-table","coffee-table","foundry"],

  ["sakura-counter","Sakura counter",2,1,155,"dexterity",0.1,"Kitchen","counter","coffee-table","sakura"],
  ["sakura-sink","Sakura sink",2,1,265,"dexterity",0.2,"Kitchen","counter-sink","sink","sakura"],
  ["sakura-vanity","Sakura vanity",2,1,295,"charisma",0.2,"Bath & laundry","vanity","sink","sakura"],
  ["sakura-kotatsu","Sakura kotatsu",2,2,170,"luck",0.1,"Living","coffee-table","coffee-table","sakura"],

  ["royale-counter","Royale counter",2,1,260,"dexterity",0.1,"Kitchen","counter","coffee-table","royale"],
  ["royale-sink","Royale sink",3,1,420,"dexterity",0.2,"Kitchen","counter-sink","sink","royale"],
  ["royale-island","Royale island",4,2,625,"stamina",0.2,"Kitchen","island","table-two","royale"],
  ["royale-banquet","Royale banquet",4,2,435,"charisma",0.2,"Dining","table-two","table-two","royale"],

  ["glacier-counter","Glacier counter",2,1,230,"dexterity",0.1,"Kitchen","counter","coffee-table","glacier"],
  ["glacier-sink","Glacier sink",2,1,395,"dexterity",0.2,"Kitchen","counter-sink","sink","glacier"],
  ["glacier-vanity","Glacier vanity",2,1,440,"charisma",0.2,"Bath & laundry","vanity","sink","glacier"],
  ["glacier-facet","Glacier octagon",2,2,340,"charisma",0.2,"Dining","table-two","table-two","glacier"],

  ["solstice-counter","Solstice counter",2,1,220,"dexterity",0.1,"Kitchen","counter","coffee-table","solstice"],
  ["solstice-sink","Solstice sink",2,1,385,"dexterity",0.2,"Kitchen","counter-sink","sink","solstice"],
  ["solstice-vanity","Solstice vanity",3,1,455,"charisma",0.2,"Bath & laundry","vanity","sink","solstice"],
  ["solstice-sun","Solstice sundial",2,2,255,"luck",0.1,"Living","coffee-table","coffee-table","solstice"],

  ["porcelain-stand","Pedestal vanity",1,1,175,"charisma",0.2,"Bath & laundry","vanity","sink",""],
  ["tulip-bistro","Tulip bistro",2,2,125,"charisma",0.2,"Dining","table-two","table-two",""],
  ["sling-table","Sling table",2,1,90,"luck",0.1,"Living","coffee-table","coffee-table",""]
] as const;
