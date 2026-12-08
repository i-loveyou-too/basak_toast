"""Selections from the supplied GLBs. Prefixes match glTF node names."""
CORE = "05_Cozy_Collections/01_Core_Assets/"
KITCHEN = CORE + "01_Kitchen.glb"
FOOD = CORE + "02_Food_Tools.glb"
TRUCK = CORE + "03_Food_Truck.glb"
CAFE = CORE + "04_Cafe.glb"
DEVICES = CORE + "05_Furniture_Devices.glb"
FACADE = CORE + "06_Cafe_Exterior.glb"
FURNITURE = "01_Furniture/"
EXPANSION = "02_Kitchen_and_Cafe/"
GARDEN = "05_Cozy_Collections/02_Theme_Collections/individual/04_Garden_Patio/"

# ID: source, prefixes, category. Optional settings isolate geometry from collection scenes.
BINDINGS = {
    "truck_cab": (TRUCK, ("Cabin_", "Windshield", "Cab_", "Door_handle", "Front_bumper", "Headlight"), "vehicle"),
    "truck_wheels": (TRUCK, ("Wheel", "Hub"), "vehicle"),
    "truck_awning": (TRUCK, ("Awning", "Scallop"), "vehicle"),
    "truck_sign": (TRUCK, ("Sign", "Toast_"), "vehicle"),
    "truck_roof": (TRUCK, ("Roof",), "vehicle"),
    "truck_wall": (TRUCK, ("BackWall",), "vehicle"),
    "cafe_awning": (FACADE, ("Facade_Awning", "Facade_Scallop"), "building"),
    "cafe_roof": (FACADE, ("Facade_Roof",), "building"),
    "cafe_window": (FACADE, ("Facade_WindowFrame-1.85", "Facade_Glass-1.85", "Facade_Mullion-1.85", "Facade_WindowSill-1.85"), "building"),
    "cafe_sign": (FACADE, ("Facade_Sign", "Facade_Toast"), "building"),
    "cafe_counter": (CAFE, ("Counter_Base", "Counter_Top", "Counter_Flute"), "furniture"),
    "prep_cabinet": (EXPANSION + "16_Assembly_station.glb", ("16_Assembly_station__00", "16_Assembly_station__010", "16_Assembly_station__011", "16_Assembly_station__012", "16_Assembly_station__013", "16_Assembly_station__014"), "kitchen"),
    "griddle": (KITCHEN, ("Griddle_", "Control_"), "kitchen"),
    "board": (KITCHEN, ("Assembly_Board", "Board_Grain"), "kitchen"),
    "mold": (KITCHEN, ("Egg_Mold_0", "Egg_Mold_Handle_0"), "tool"),
    "spatula": (KITCHEN, ("Spatula_",), "tool"),
    "butter": (KITCHEN, ("Butter_",), "ingredient"),
    "sauce_bottle": (KITCHEN, ("Sauce_",), "tool"),
    "egg_pitcher": (FOOD, ("Mix_",), "tool"),
    "bread_bin": (FURNITURE + "10_Bread_crate.glb", (), "kitchen"),
    "ham_tray": (FOOD, ("Ham",), "kitchen"),
    "cheese_tray": (FOOD, ("Cheese",), "kitchen"),
    "wrap_station": (FOOD, ("Takeaway_",), "kitchen"),
    "fridge": (EXPANSION + "11_Retro_fridge.glb", (), "kitchen"),
    "bread_shelf": (FURNITURE + "06_Bread_wall_shelf.glb", (), "furniture"),
    "table": (DEVICES, ("Table_",), "furniture"),
    "chair": (DEVICES, ("Seat_A_",), "furniture"),
    "bin": (DEVICES, ("Trash_",), "furniture"),
    "plant": (DEVICES, ("Tall_Plant_",), "furniture"),
    "lamp": (GARDEN + "StreetLamp.glb", (), "theme"),
    "cashier": (FURNITURE + "01_Cashier_counter.glb", (), "furniture"),
    "display_case": (FURNITURE + "05_Bakery_display.glb", (), "furniture"),
    "pickup": (EXPANSION + "19_Pickup_counter.glb", ("19_Pickup_counter__00", "19_Pickup_counter__01", "19_Pickup_counter__02"), "furniture"),
    "kiosk": (DEVICES, ("Kiosk_",), "furniture"),
    "tablet": (DEVICES, ("Tablet_",), "furniture"),
    "bread_raw": (KITCHEN, ("Bread_Raw_",), "ingredient"),
    "bread_golden": (KITCHEN, ("Bread_Golden_",), "ingredient"),
    "bread_burnt": (KITCHEN, ("Bread_Burnt_",), "ingredient"),
    "egg": (KITCHEN, ("Corn_Egg", "Egg_Corn_"), "ingredient"),
    "ham": (KITCHEN, ("Ham_Slice",), "ingredient"),
    "bacon": (KITCHEN, ("Bacon_",), "ingredient"),
    "cheese": (KITCHEN, ("Cheese_Slice",), "ingredient"),
    "lettuce": (EXPANSION + "Ingredients/Lettuce.glb", (), "ingredient"),
    "tomato": (EXPANSION + "Ingredients/Tomato.glb", (), "ingredient"),
    "sandwich": (FOOD, ("Sandwich_bottom", "Sandwich_top", "Sandwich_egg", "Sandwich_ham", "Sandwich_cheese"), "ingredient"),
}

MASCOTS = CORE + "07_Staff_Mascots.glb"
STAFF_PARTS = {
    "body": ("body", "head", "ear", "eye", "cheek", "muzzle", "nose", "apron", "pocket", "strap", "tail", "hat"),
    "left_arm": ("arm-1",),
    "right_arm": ("arm1",),
    "left_foot": ("foot-1",),
    "right_foot": ("foot1",),
}
for mascot in ("Bori", "Momo", "Dodo"):
    for role, prefixes in STAFF_PARTS.items():
        BINDINGS[f"{mascot.lower()}_{role}"] = (MASCOTS, tuple(f"{mascot}_{prefix}" for prefix in prefixes), "character")

HALVES = {"bread_raw", "bread_golden", "bread_burnt", "egg", "ham", "bacon"}
