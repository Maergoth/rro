import type {RoleEquipmentDefinition} from "./types.js";

// Inventory IDs describe ownership. Art IDs identify a compatible icon and
// wearable mesh. A limited edition can use the same rig as the shop model.
export type ShiftReward = {
  id: string;
  artId: string;
  name: string;
  description: string;
  rarity: "purple" | "orange";
  stat: string;
  priceCents: number;
};

export function compileWorkItems(stock: RoleEquipmentDefinition[], rewards: ShiftReward[]) {
  const catalog=new Map<string,RoleEquipmentDefinition>();
  for (const item of stock) {
    catalog.set(item.id,{...item,artId:item.id,lootOnly:false,rarity:item.qualityTier==="basic"?"green":"blue"});
  }
  for (const reward of rewards) {
    const {id,artId,name,description,priceCents,rarity,stat}=reward;
    const source=catalog.get(artId);
    if (!source || source.lootOnly || source.kind!=="equipment" || source.allowedRoleIds.length!==1)
      throw new Error(`${id} must reference a role-specific shop model.`);
    if (!id || catalog.has(id) || !name || !description || !stat || !["purple","orange"].includes(rarity) ||
        !Number.isSafeInteger(priceCents) || priceCents<=0)
      throw new Error(`Invalid shift reward ${id}.`);
    const role=source.allowedRoleIds[0]!;
    catalog.set(id,{
      ...source, id, artId, name, description, priceCents, rarity, lootOnly:true, requiredRoleLevel:1,
      qualityTier:rarity==="orange"?"premium":"specialist",
      roleStats:{[role]:{[stat]:rarity==="orange"?30:22}},
      tags:[...source.tags,"shift-reward"],
    });
  }
  return [...catalog.values()];
}
