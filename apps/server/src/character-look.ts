// Only the visible outfit travels between players. Keep the full inventory,
// stats and account information private.
export function characterLook(character:Record<string,unknown>,accessories:string[]) {
  return {accessories,creator:character.creator_json ? JSON.parse(String(character.creator_json)) : null,
    outfit:character.outfit,primaryColor:character.primary_color,secondaryColor:character.secondary_color,
    skinTone:character.skin_tone,hairStyle:character.hair_style,hairColor:character.hair_color};
}
