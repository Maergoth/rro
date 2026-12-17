// The original F001…F229 numbers are also 3D model keys. Equipment with
// its own supply model receives a builder sprite after that numbered set.
export const suppliedModels = new Set(["mop-bucket", "broom", "vacuum", "bain-marie", "bar-well"]);
export const furnitureOrder = (a, b) => Number(suppliedModels.has(a.id)) - Number(suppliedModels.has(b.id));
