"""Resolve authored art guidance and image references for one generation request."""

from __future__ import annotations

import csv
from dataclasses import dataclass
import json
from pathlib import Path
import re
from unicodedata import normalize


_KINDS = {"CUSTOM", "EQUIPMENT", "PROP", "CREATURE", "ENVIRONMENT", "SURFACE"}
_VIEWS = {"AUTO", "FRONT", "SIDE", "BACK", "TOP"}
_BONEWORN = Path("source_assets/creatures/races/boneworn")
_FIT = _BONEWORN / "base_race/references/equipment_fit"
_IRON_DETAIL = "texture_style_references/skyrim/png/studies/equipment/iron_rivet_detail.png"
_APPROVED = {
    "leather": _BONEWORN / "equipment/hands/long_leather_glove/references/orthographic_concept/front.png",
    "iron": _BONEWORN / "base_race/references/equipment_concepts/iron_helmet/spartan_concept/front.png",
}
# Same category IDs as the project's curated manifests and reference selector.
_MATERIALS = {
    "iron": ("iron", "metal"), "steel": ("steel", "metal"), "metal": ("metal", "steel", "iron"),
    "leather": ("leather",), "cloth": ("cloth",), "fur": ("fur",),
    "ceramic": ("ceramic",), "glass": ("glass",), "gem": ("gem",), "paper": ("paper",),
    "stone": ("stone_masonry_paving", "natural_rock"),
    "masonry": ("stone_masonry_paving",), "rock": ("natural_rock",),
    "wood": ("wood", "timber_planks", "bark"), "timber": ("timber_planks", "wood"),
    "grass": ("grass_moss_lichen",), "moss": ("grass_moss_lichen",), "lichen": ("grass_moss_lichen",),
    "soil": ("soil_dirt",), "dirt": ("soil_dirt",), "forest_floor": ("forest_floor",), "ash": ("ash",),
    "mud": ("mud_riverbed",), "gravel": ("sand_gravel",), "sand": ("sand_gravel",),
    "snow": ("snow",), "ice": ("ice",), "bark": ("bark",),
    "foliage": ("foliage_cards",), "plaster": ("plaster_stucco",), "roofing": ("roofing",),
    "bone": ("bone_horn",), "horn": ("bone_horn",),
    "copper": ("metal",), "bronze": ("metal",), "gold": ("metal",), "silver": ("metal",),
    "brass": ("metal",), "pewter": ("metal",),
}
_MATERIAL_ALIASES = {
    "wooden": "wood", "ashwood": "wood", "frassino": "wood",
    "metallic": "metal", "metallo": "metal", "metallico": "metal",
    "metallica": "metal", "muddy": "mud", "fangoso": "mud", "fangosa": "mud",
    "ferro": "iron", "acciaio": "steel", "cuoio": "leather", "pelle": "leather",
    "stoffa": "cloth", "tessuto": "cloth", "pietra": "stone", "mattoni": "masonry",
    "roccia": "rock", "legno": "wood", "erba": "grass", "terra": "soil", "fango": "mud",
    "ghiaia": "gravel", "sabbia": "sand", "foglie": "foliage", "intonaco": "plaster",
    "neve": "snow", "ghiaccio": "ice", "corteccia": "bark",
    "mossy": "moss", "muschio": "moss", "licheni": "lichen", "lichene": "lichen",
    "pelt": "fur", "pelts": "fur", "pelliccia": "fur", "pottery": "ceramic", "ceramica": "ceramic",
    "vetro": "glass", "gemstone": "gem", "gemma": "gem", "parchment": "paper", "pergamena": "paper",
    "carta": "paper", "cenere": "ash", "shingles": "roofing", "shingle": "roofing", "tegole": "roofing",
    "osso": "bone", "ossa": "bone", "corno": "horn", "rame": "copper", "bronzo": "bronze",
    "oro": "gold", "argento": "silver", "ottone": "brass", "peltro": "pewter",
}
# Ordered native sources for the conditions that filename token overlap cannot distinguish.
_SURFACE_VARIANTS = {
    "forest_floor": (
        ({"pine", "conifer", "pino", "conifere"}, "pineforest01"),
        ({"tundra"}, "tundra01"), (set(), "fallforestleaves01"),
    ),
    "grass": (
        ({"coast", "beach", "costa", "spiaggia"}, "coastbeachgrass01"),
        ({"marsh", "palude"}, "frozenmarshgrass01"),
        ({"forest", "woodland", "bosco", "foresta"}, "fallforestgrass01"),
        (set(), "fieldgrass01"),
    ),
    "moss": (({"tundra", "alpine", "alpino"}, "tundramoss01"), (set(), "reachmoss01")),
    "lichen": ((set(), "frozenmarshlichen01"),),
    "rock": (
        ({"moss", "mossy", "muschio"}, "reachmossyrocks01"),
        ({"basalt", "basalto"}, "dlc2basaltside"),
        ({"cave", "caverna", "grotta"}, "caverocktile01"),
        ({"cliff", "slab", "montagna"}, "mountainslab01"), (set(), "rocks01"),
    ),
    "snow": (
        ({"trail", "path", "sentiero"}, "dirtsnowpath01"),
        ({"grass", "erba"}, "grasssnow01"),
        ({"rock", "rocks", "roccia"}, "snowrocks01"), (set(), "snow01landscape"),
    ),
    "ice": (
        ({"marsh", "lake", "pond", "palude", "lago"}, "frozenmarshice01"),
        ({"cracked", "fractured", "glacier", "fessurato", "ghiacciaio"}, "glacierslab"),
        ({"cave", "caverna", "grotta"}, "icecavewall02"), (set(), "icefrozen02"),
    ),
    "bark": (
        ({"aspen", "pioppo"}, "treeaspenbarkcomp"),
        ({"pine", "pino"}, "treepineforestbarkcomp"),
        ({"dead", "deadwood", "morta", "secca"}, "wrtreedeadbark01"),
        (set(), "wrtreealivebark01"),
    ),
    "sand": (
        ({"seafloor", "seabed", "ocean", "underwater", "silt", "limo", "fondale"}, "coastoceanfloor01"),
        ({"gravel", "pebbles", "pebbly", "ghiaia", "ghiaietto", "ciottoli"}, "coastbeach01"),
        ({"fine", "fina", "sottile"}, "coastbeach02"), (set(), "coastbeach01"),
    ),
    "masonry": (({"dressed", "ashlar", "squared", "squadrata"}, "wrstoneblocks01"),),
    "timber": (
        ({"staff", "post", "pole", "bastone", "palo"}, "woodpost02"),
        ({"floor", "floorboards", "pavimento"}, "wrwoodfloorint01"),
        ({"logs", "trunks", "tronchi"}, "riftenlogsiding01"), (set(), "wrwoodplanks01"),
    ),
    "roofing": (({"slate", "ardesia"}, "sroofslate01"), (set(), "riftenroofshingles01")),
}
_FIT_SUBJECTS = (
    ({"helmet", "helm", "elmo", "casco"}, "head"),
    ({"chestpiece", "breastplate", "chest", "torso", "corazza"}, "torso"),
    ({"pauldron", "pauldrons", "shoulder", "shoulders", "spallaccio", "spallacci", "spallina", "spalline"}, "shoulders"),
    ({"greaves", "pants", "gambali", "pantaloni"}, "legs"),
)
_BOOTS = {"boot", "boots", "stivale", "stivali", "stivaletto", "stivaletti"}
_SHORT_BOOTS = {"ankle", "short", "corto", "corti", "caviglia", "stivaletto", "stivaletti"}
_PLATE = {"plate", "plates", "plated", "piastra", "piastre"}
_GENERIC_METAL = {"metal", "metallic", "metallo", "metallico", "metallica"}
_METALS = {"iron", "steel", "bronze", "copper", "silver", "gold", "brass", "pewter"}
_VESSEL_TERMS = {
    "kettle", "kettles", "teapot", "teapots", "chalice", "chalices", "goblet", "goblets",
    "tankard", "tankards", "mug", "mugs", "jug", "jugs", "bowl", "bowls",
    "teiera", "teiere", "calice", "calici", "boccale", "boccali", "caraffa", "caraffe",
}
_NAMED_PROP_METAL = {
    "brass": ("equipment_dwarven_mace.png",
              "Native Skyrim visual analog for subdued straw-yellow brass. Read plain metal areas for color and "
              "restrained diffuse contrast. The referenced game alloy and design do not define the new prop."),
    "copper": ("item_kettle.png",
               "Native Skyrim kettle diffuse for painted contact and edge response. Follow the brief or an "
               "explicit color sample for copper pigment and use original construction."),
    "gold": ("item_gold_ingot.png",
             "Native gold diffuse. Match the gold palette and subdued turning highlights. Build an original prop."),
    "silver": ("item_silver_ingot.png",
               "Native silver diffuse. Use the cool pale values and quiet turning accents. Build an original prop."),
    "pewter": ("item_silverware.png",
               "Native Skyrim visual analog for diffuse contrast. Keep the requested pewter darker and softer "
               "than the pictured silver. Use the sample for shade transitions only, with original construction."),
}
_GLOVES = {"glove", "gloves", "guanto", "guanti", "gauntlet", "gauntlets"}
_LONG_GLOVES = {"long", "lungo", "lunghe", "lunghi", "cuff", "forearm", "gauntlet", "avambraccio", "polsino"}
_WOODEN_BOW_TYPES = {"longbow", "longbows", "shortbow", "shortbows", "selfbow", "selfbows"}
_BOWS = {"bow", "bows", "arco", "archi"} | _WOODEN_BOW_TYPES
_EQUIPMENT_SHAPES = (
    (_BOOTS, "boots"),
    (_GLOVES, "gloves"),
    ({"pauldron", "pauldrons", "shoulder", "shoulders", "spallaccio", "spallacci", "spallina", "spalline"}, "pauldrons"),
    ({"helmet", "helm", "elmo", "casco"}, "helmet"),
    ({"chestpiece", "breastplate", "chest", "torso", "cuirass", "corazza", "pettorale"}, "chest"),
    ({"shield", "shields", "scudo", "scudi"}, "shield"),
    ({"robe", "robes", "vestment", "vestments", "tunica", "tuniche"}, "robe"),
    ({"hood", "hoods", "cappuccio", "cappucci"}, "hood"),
    ({"hat", "hats", "cap", "caps", "cappello", "cappelli"}, "hat"),
    ({"circlet", "circlets", "diadem", "diadems", "diadema", "diademi"}, "circlet"),
    ({"pants", "trousers", "breeches", "pantaloni", "calzoni"}, "pants"),
    ({"amulet", "amulets", "pendant", "necklace", "amuleto", "collana"}, "amulet"),
    ({"ring", "rings", "anello", "anelli"}, "ring"),
    ({"weapon", "sword", "dagger", "axe", "mace", "hammer", "staff", "spear",
      "greatsword", "warhammer", "warhammers", "battleaxe", "battleaxes", "crossbow", "crossbows",
      "arrow", "arma", "spada", "spadone", "pugnale", "ascia", "mazza", "martello",
      "balestra", "balestre", "bastone", "lancia", "freccia"} | _BOWS, "weapon"),
)
_WEAPON_SHAPES = (
    ({"warhammer", "warhammers"}, "warhammer"),
    ({"battleaxe", "battleaxes"}, "battleaxe"), ({"crossbow", "crossbows", "balestra", "balestre"}, "crossbow"),
    ({"sword", "spada"}, "sword"), ({"dagger", "pugnale"}, "dagger"),
    ({"axe", "ascia"}, "axe"), ({"mace", "mazza"}, "mace"),
    ({"hammer", "martello"}, "hammer"), (_BOWS, "bow"),
    ({"staff", "bastone"}, "staff"), ({"spear", "lancia"}, "spear"),
    ({"greatsword", "spadone"}, "greatsword"), ({"arrow", "freccia"}, "arrow"),
)
_METAL_WEAPON_TYPES = {"sword", "greatsword", "dagger", "axe", "battleaxe", "mace", "hammer", "warhammer"}
_GRIP_TERMS = {"grip", "hilt", "handle", "impugnatura", "elsa", "manico"}
_ARMOR_ATLAS_TERMS = {
    "boots": _BOOTS,
    "gloves": _GLOVES,
    "pauldrons": {"pauldron", "pauldrons", "shoulder", "shoulders", "armor", "armour", "cuirass"},
    "helmet": {"helmet", "helm"},
    "chest": {"armor", "armour", "cuirass", "breastplate"},
    "shield": {"shield"},
}
_ENVIRONMENT_SHAPES = (
    ({"arch", "arches", "arco", "archi"}, {"arch", "arches"}),
    ({"door", "doors", "porta", "porte", "portone", "portoni"}, {"door", "doors"}),
    ({"wall", "walls", "muro", "muri", "parete"}, {"wall", "walls"}),
    ({"pillar", "pillars", "column", "columns", "pilastro", "colonna"}, {"pillar", "pillars", "columns"}),
    ({"stair", "stairs", "steps", "scala", "gradini"}, {"stairs", "steps"}),
    ({"tree", "trees", "albero", "alberi"}, {"tree", "trees"}),
)
_CREATURE_FAMILIES = {
    "aquatic": {"aquatic", "fish", "fishes", "pesce", "pesci", "acquatico", "acquatica"},
    "arthropod": {"arthropod", "insect", "insects", "arachnid", "artropode", "insetto", "insetti", "aracnide", "crostaceo"},
    "avian": {"avian", "bird", "birds", "uccello", "uccelli"},
    "construct": {"construct", "dwarven", "dwemer", "automaton", "automatone", "automa", "golem", "costrutto"},
    "dragon": {"dragon", "dragons", "drago", "draghi", "drake", "wyvern", "viverna"},
    "elemental": {"elemental", "elementals", "elementale", "elementali", "atronach"},
    "floating": {"floating", "levitating", "levitante", "fluttuante", "netch"},
    "humanoid": {"humanoid", "humanoids", "human", "humans", "elf", "elves", "orc", "orcs",
                 "umanoide", "umanoidi", "umano", "umani", "elfo", "elfi", "orco", "orchi"},
    "undead": {"undead", "zombie", "wight", "ghost", "specter", "fantasma", "spettro", "non morto", "non morti"},
    "wildlife": {"wildlife", "quadruped", "quadrupeds", "animal", "fauna", "animale", "quadrupede", "quadrupedi"},
}
_CREATURE_NAMES = (
    ("skeleton", "skeletons", "scheletro", "scheletri", "boneworn", "boneworm", "boneborn"),
    ("female_draugr", "draugr femmina"), ("hulking_draugr", "draugr colossale"),
    ("vampire_lord", "vampire", "vampiro"), ("vampire_lord_female", "female vampire lord", "vampira"),
    ("frostbite_spider", "spider", "spiders", "ragno", "ragni", "black widow", "vedova nera"),
    ("albino_spider", "white spider", "ragno albino", "ragno bianco"),
    ("chaurus_hunter", "hunter chaurus"), ("mudcrab", "crab", "granchio"),
    ("dwarven_spider", "dwemer spider", "ragno dwemer"), ("dwarven_sphere", "dwemer sphere", "sfera dwemer"),
    ("steam_centurion", "dwarven centurion", "centurione dwemer"),
    ("standard_dragon", "dragon", "dragons", "drago", "draghi", "drake", "wyvern", "viverna"),
    ("legendary_dragon", "drago leggendario"), ("revered_dragon", "drago venerato"),
    ("flame_atronach", "fire atronach", "atronach del fuoco", "elementale del fuoco"),
    ("frost_atronach", "ice atronach", "atronach del gelo", "elementale del ghiaccio"),
    ("ice_wraith", "spettro del ghiaccio"), ("ash_spawn", "creatura di cenere"),
    ("storm_atronach", "atronach della tempesta", "elementale del fulmine"),
    ("werewolf", "werewolves", "lupo mannaro", "licantropo"), ("werebear", "orso mannaro"),
    ("troll_in_armor", "armored troll", "armoured troll", "troll corazzato"),
    ("frost_giant", "ice giant", "gigante del gelo", "gigante di ghiaccio"), ("giant", "gigante"),
    ("timber_wolf", "wolf", "wolves", "lupo", "lupi"), ("brown_bear", "bear", "orso", "orso bruno"),
    ("sabre_cat", "saber cat", "sabre tooth", "saber tooth", "cat", "gatto", "tigre dai denti a sciabola"),
    ("domestic_dog", "dog", "cane"), ("highland_cattle", "cow", "cattle", "mucca"),
    ("bristleback_boar", "boar", "cinghiale"), ("horse", "cavallo"), ("goat", "capra"),
    ("elk", "deer", "cervo"), ("doe", "cerva"), ("red_fox", "fox", "volpe"),
    ("hare", "rabbit", "lepre", "coniglio"), ("mammoth", "mammut"),
    ("slaughterfish", "fish", "pesce"), ("salmon", "salmone"), ("hawk", "falco"),
    ("bone_hawk", "falco d'ossa"),
    ("small_bird", "bird", "uccello"), ("chicken", "gallina", "pollo"),
    ("bee", "ape"), ("dragonfly", "libellula"), ("monarch_butterfly", "butterfly", "farfalla"),
    ("luna_moth", "moth", "falena"), ("netch_calf", "baby netch", "cucciolo di netch"),
    ("altmer", "high elf", "elfo alto", "elfo nobile"), ("bosmer", "wood elf", "elfo dei boschi"),
    ("dunmer", "dark elf", "elfo oscuro"), ("orsimer", "orc", "orcs", "orco", "orchi"),
    ("argonian", "argoniano", "lizardfolk", "lizard folk"), ("breton", "bretone"), ("imperial", "imperiale"),
    ("khajiit", "catfolk", "cat folk"), ("nord", "nordico"), ("redguard", "guardiarossa"),
    ("nord_child", "nordic child", "bambino nordico"), ("nord_elder", "elder nord", "anziano nordico"),
)
_CREATURE_SKIN_TERMS = {"skin", "pelle", "cute"}
# Native atlas pixel bounds verified during the skin study. The PNG itself remains an atlas until crop inputs exist.
_CREATURE_SKIN_REGIONS = {
    "hagraven": ((1192, 772, 1360, 1000), "Healthy matte arm skin and low-contrast local pigment."),
    "vampire_lord": ((1230, 724, 1480, 923), "Quiet cool skin and subtle changes near thin contours."),
    "giant": ((1660, 660, 1932, 923), "Skin values beneath discontinuous sparse hair."),
    "troll": ((708, 1018, 1020, 1248), "The short transition from hair to bare skin and adjacent painted values."),
    "horker": ((1195, 654, 1507, 925), "Bare slate-toned skin and contact darkening in folds."),
    "mammoth": ((1352, 622, 1550, 1000), "Creases and tonal response of thicker skin."),
    "draugr": ((1152, 1690, 1455, 1940), "Skin pigmentation and dark contact in sheltered folds."),
    "falmer": ((1550, 685, 1770, 918), "Bare skin color, slightly warmer folds and shallow local highlights."),
    "skeever": ((1630, 561, 1820, 780), "Local skin color and how details fade into the surrounding surface."),
}
_CREATURE_DEFAULTS = {
    "aquatic": "slaughterfish", "arthropod": "frostbite_spider", "avian": "hawk",
    "construct": "steam_centurion", "dragon": "standard_dragon", "elemental": "frost_atronach",
    "floating": "netch", "humanoid": "imperial", "undead": "skeleton", "wildlife": "timber_wolf",
}
_MUD_MATERIAL = (
    "Keep mud dominant. Use connected areas of compacted damp brown clay and smooth silt, clustered "
    "medium-sized earth clods with distinct broken contours, and subtly darker wet depressions. "
    "Use restrained warm umber and cool earthy brown variations. Preserve quiet areas between clods. "
    "If the brief allows inclusions, use a few partly buried pebbles or organic pieces gathered in "
    "irregular localized groups. Keep standing water, moss, vegetation and larger rocks limited to "
    "requests that call for them. The detail should read at gameplay size as real sediment structure, "
    "without blurred brown clouds, blanket speckle, evenly scattered noise or shine baked into diffuse."
)
_ART_HEADINGS = {
    "art direction", "artstyle", "art style", "visual style", "visual direction",
    "image generation", "imagegen", "image references", "image reference workflow",
    "texture authoring", "material style", "rendering and materials",
    "modeling reference views", "imagegen concept art", "start a 3d equipment or item concept",
}
_HEADING = re.compile(r"^(#{1,6})\s+(.+?)\s*$", re.MULTILINE)
_LINK = re.compile(r"\[([^\]\n]+)\]\([^)\n]+\)")
_MICRODETAIL = (
    "Default surface detail: omit repetitive grids, cellular patterns, hairline glyphs, uniform speckle and "
    "all-over artificial noise. Keep broad and medium-scale material values readable. Use fine grain or other "
    "microdetail only when explicitly requested."
)
_SURFACE_CONDITION = (
    "Follow the artist's requested surface condition. Keep a clean or new object clean or new. Add abrasion, "
    "edge wear, oxidation, dirt or damage only when requested, present in the approved design, or supported "
    "by visible construction or damage. Ordinary edges alone do not imply wear. Use material references for "
    "palette and material response without importing their wear into a clean design. Highlights can describe "
    "form and light without adding painted abrasion. For a revision, preserve the approved surface condition "
    "and intentional details outside the requested change."
)


@dataclass(frozen=True)
class ProjectContext:
    """Image directions and ordered local attachments resolved at generation time."""

    instructions: str
    references: tuple[tuple[Path, str], ...] = ()
    warnings: tuple[str, ...] = ()


def _tokens(text):
    folded = normalize("NFKD", text.casefold())
    return re.findall(r"[a-z0-9]+", folded)


def _words(text):
    return set(_tokens(text))


def _contained_file(root, relative, extensions):
    relative = Path(relative)
    if relative.is_absolute() or relative.drive or ".." in relative.parts:
        return None
    try:
        path = (root / relative).resolve()
    except (OSError, RuntimeError):
        return None
    if not path.is_relative_to(root) or path.suffix.casefold() not in extensions:
        return None
    return path if path.is_file() else None


def _png_file(root, relative):
    file = _contained_file(root, relative, {".png"})
    if file is not None:
        with file.open("rb") as stream:
            if stream.read(8) == b"\x89PNG\r\n\x1a\n":
                return file
    return None


def _find_root(root):
    if not root:
        return None
    try:
        root = Path(root).expanduser().resolve()
    except (OSError, RuntimeError):
        raise ValueError("Choose the project folder containing AGENTS.md.") from None
    if root.name.casefold() == "docs" and (root.parent / "AGENTS.md").is_file():
        root = root.parent
    if not root.is_dir() or _contained_file(root, "AGENTS.md", {".md"}) is None:
        raise ValueError("Choose the project folder containing AGENTS.md.")
    return root


def _markdown(root, path):
    file = _contained_file(root, path, {".md"})
    return file.read_text(encoding="utf-8-sig") if file else ""


def _style_excerpt(text):
    text = re.sub(r"(?ms)^([\x60]{3,}|~{3,}).*?^\1\s*$", "", text)
    text = _LINK.sub(r"\1", text)
    return "\n".join(line.rstrip() for line in text.splitlines()).strip()


def _section(markdown, title):
    headings = list(_HEADING.finditer(markdown))
    for index, heading in enumerate(headings):
        if heading.group(2).casefold() == title.casefold():
            end = next(
                (other.start() for other in headings[index + 1:] if len(other.group(1)) <= len(heading.group(1))),
                len(markdown),
            )
            return _style_excerpt(markdown[heading.end():end])
    return ""


def _project_guidance(root, kind, materials, editing, equipment_category=None, plate_equipment=False, *,
                      oblique_concept=False, round_vessel=False):
    import tomllib

    agents = _markdown(root, "AGENTS.md")
    brief = _markdown(root, "docs/art/material-generation-brief.md")
    if brief:
        sections = ["Shared finish"]
        sections.append({"SURFACE": "Flat surfaces", "CREATURE": "Creatures"}.get(kind, "3D items"))
        if oblique_concept:
            sections.append("Three-quarter concepts")
        if round_vessel:
            sections.append("Round vessels")
        if editing:
            sections.append("Revisions")
        elif plate_equipment:
            sections.append("Plate condition")
        if kind == "EQUIPMENT" and equipment_category == "chest":
            sections.append("Torso scope")

        parts = [_section(agents, "ImageGen visual defaults"), *(_section(brief, title) for title in sections)]
        for line in _section(brief, "Material cues").splitlines():
            fields = line.strip("|").split("|")
            if line.startswith("|") and len(fields) == 2:
                names, guidance = (field.strip() for field in fields)
                if set(names.split(", ")).intersection(materials):
                    parts.append(guidance)
        return "\n\n".join(filter(None, dict.fromkeys(parts)))

    workflow = _markdown(root, "docs/art/image-reference-workflow.md")
    style = _markdown(root, "docs/art/equipment-texture-style.md")
    image_rules = _section(agents, "AI Pipeline image rules")
    root_parts = []
    if kind in {"EQUIPMENT", "PROP", "ENVIRONMENT"}:
        root_parts.append(_section(agents, "Start a 3D equipment or item concept"))
    if kind == "CREATURE":
        root_parts.append(_section(agents, "Creature modeling pose"))
    for heading in _HEADING.finditer(agents):
        title = heading.group(2).casefold()
        if title not in _ART_HEADINGS:
            continue
        if title in {"start a 3d equipment or item concept", "modeling reference views"}:
            # Framing is owned by the selected type and view at runtime.
            continue
        root_parts.append(_section(agents, title))
    if not workflow:
        # A non-RPG project can supply its own explicitly named art sections.
        if not image_rules and not root_parts and not _HEADING.search(agents):
            root_parts = [_style_excerpt(paragraph) for paragraph in agents.split("\n\n")
                          if _words(paragraph) & {"texture", "textures", "image", "images", "style", "visual"}]
        return "\n\n".join(filter(None, dict.fromkeys([*root_parts, image_rules])))

    row = {
        "SURFACE": "Flat terrain or surface texture",
        "CREATURE": "Creature concept",
        "EQUIPMENT": "3D equipment, prop, or environment piece",
        "PROP": "3D equipment, prop, or environment piece",
        "ENVIRONMENT": "3D equipment, prop, or environment piece",
    }[kind]
    excerpt = next((line.split("|")[3].strip() for line in workflow.splitlines()
                    if line.startswith(f"| {row} |") and len(line.split("|")) >= 5), "")
    parts = [*root_parts, _style_excerpt(excerpt), _section(workflow, "Study the material before PBR")]
    if kind in {"EQUIPMENT", "PROP", "ENVIRONMENT"}:
        skill = _markdown(root, "codex/plugins/godot-rpg-game/skills/godot-rpg-game-textures/SKILL.md")
        parts.append(_section(skill, "Author equipment materials"))
    agent_path = _contained_file(root, "codex/agents/custom/rpg_generalist.toml", {".toml"})
    if agent_path:
        with agent_path.open("rb") as stream:
            instructions = tomllib.load(stream).get("developer_instructions", "")
        for paragraph in instructions.split("\n\n"):
            paragraph = paragraph.strip()
            if paragraph.startswith("For a concept, texture") or (editing and paragraph.startswith("For revisions,")):
                parts.append(_style_excerpt(paragraph))
    if kind == "SURFACE":
        natural = {"stone", "rock", "soil", "dirt", "mud", "gravel", "grass", "foliage", "sand", "snow", "ice", "bark"}
        if natural.intersection(materials):
            parts.append(_section(workflow, "Natural surface textures"))
        if "mud" in materials:
            parts.append(_section(workflow, "Tileable mud") or _MUD_MATERIAL)
    if style:
        microdetail = _section(style, "Default microdetail policy")
        if kind == "SURFACE":
            microdetail = "\n\n".join(paragraph for paragraph in microdetail.split("\n\n")
                                      if paragraph.startswith(("Leave fine surface layers", "Add pores")))
        parts.append(microdetail)
        if editing:
            parts.append(_section(style, "Revise an approved surface"))
        if kind == "EQUIPMENT":
            parts.append(_section(style, "Match the in-game finish"))
            if {"iron", "steel", "metal"}.intersection(materials):
                parts.append(_section(style, "Read plate as metal"))
            if plate_equipment and not editing:
                parts.append(_section(style, "Default finish for plate equipment"))
            if equipment_category == "chest":
                parts.append(_section(style, "Chest armor reference scope"))
        parts.extend(paragraph for paragraph in _section(style, "Start from the approved finish").split("\n\n")
                     if paragraph.startswith("Use the same diffuse-first hierarchy"))
        intro = style.split("\n\n", 2)
        if kind in {"EQUIPMENT", "PROP"} and len(intro) >= 2:
            parts.append(_style_excerpt(intro[1]))
        material_rows = {"iron": "Iron and steel", "steel": "Iron and steel", "metal": "Iron and steel", "leather": "Leather",
                         "cloth": "Cloth", "wood": "Wood", "timber": "Wood"}
        selected = {material_rows[name] for name in materials if name in material_rows}
        for line in style.splitlines():
            if line.startswith("| ") and len(line.split("|")) >= 4 and line.split("|")[1].strip() in selected:
                parts.append(_style_excerpt(line.split("|")[2].strip()))
    return "\n\n".join(filter(None, dict.fromkeys([*parts, image_rules])))


def _catalog(root, relative, as_csv=False):
    file = _contained_file(root, relative, {".csv"} if as_csv else {".json"})
    if file is None:
        return []
    if as_csv:
        with file.open(encoding="utf-8-sig", newline="") as stream:
            return list(csv.DictReader(stream))
    data = json.loads(file.read_text(encoding="utf-8-sig"))
    if isinstance(data, dict):
        data = data.get("rows")
    return [entry for entry in data if isinstance(entry, dict)] if isinstance(data, list) else []


def _material_names(text, *, bow=False, creature=False):
    text = re.sub(r"\bash[\s_-]+wood\b", "wood", text, flags=re.IGNORECASE)
    if bow:
        text = re.sub(r"\bash[-–](?:gr[ae]y|colou?red)\b", "", text, flags=re.IGNORECASE)
        if not (_words(text) & {"volcanic", "vulcanica", "vulcanico"}):
            text = re.sub(r"\bash\b", "wood", text, flags=re.IGNORECASE)
    words = _tokens(text)
    phrase = f" {' '.join(words)} "
    matches = []
    for word in words:
        if creature and word in _CREATURE_SKIN_TERMS:
            matches.append("skin")
        elif word in _MATERIALS or word in _MATERIAL_ALIASES:
            matches.append(_MATERIAL_ALIASES.get(word, word))
    if " forest floor " in phrase or " sottobosco " in phrase:
        matches.insert(0, "forest_floor")
    names = tuple(dict.fromkeys(matches))
    return tuple(name for name in names if name != "metal") if _METALS.intersection(names) else names


def _equipment_category(words):
    return next((name for tokens, name in _EQUIPMENT_SHAPES if tokens & words), None)


def _first_equipment_category(subject, brief):
    for word in _tokens(f"{subject}\n{brief}"):
        category = _equipment_category({word})
        if category:
            return category
    return None


def _equipment_atlas_terms(words, category):
    category = category or _equipment_category(words)
    if category == "weapon":
        subtype = _weapon_type(words)
        return {subtype} if subtype else set()
    return _ARMOR_ATLAS_TERMS.get(category, set())


def _weapon_type(words):
    if {"battle", "axe"} <= words or {"ascia", "battaglia"} <= words:
        return "battleaxe"
    if {"war", "hammer"} <= words or {"martello", "guerra"} <= words:
        return "warhammer"
    return next((name for tokens, name in _WEAPON_SHAPES if tokens & words), None)


def _positive_brief(subject):
    # A prohibition describes the image, but should never select its reference.
    return re.sub(r"\b(?:no|without|senza|avoid)\s+[^.!?;,\n]+", "", subject, flags=re.IGNORECASE)


def _materials(material, subject, kind, equipment_category=None):
    lookup = _positive_brief(subject)
    lookup = re.sub(r"\b(?:iron|steel|copper|bronze|gold|silver|brass|pewter)[-–](?:blue|gr[ae]y|green|brown|red|black)\b",
                    "", lookup, flags=re.IGNORECASE)
    if kind == "CREATURE":
        for aliases in _CREATURE_NAMES:
            for alias in aliases:
                tokens = _tokens(alias)
                if len(tokens) > 1 and _material_names(alias):
                    pattern = r"\b" + r"[\s_-]+".join(tokens) + r"\b"
                    lookup = re.sub(pattern, "", lookup, flags=re.IGNORECASE)
    words = _words(lookup)
    plate_equipment = kind == "EQUIPMENT" and bool(
        (equipment_category or _equipment_category(words)) in _ARMOR_ATLAS_TERMS
        or words & (_PLATE | {"armor", "armour", "armatura"})
    )
    bow = (kind == "EQUIPMENT" and (equipment_category or _equipment_category(words)) == "weapon"
           and _weapon_type(words) == "bow")
    brief_names = _material_names(lookup, bow=bow, creature=kind == "CREATURE")
    if not material:
        if bow and not brief_names and words & _WOODEN_BOW_TYPES:
            return ("wood",)
        if plate_equipment and words & (_PLATE | _GENERIC_METAL | {"breastplate"}) and not _METALS.intersection(brief_names):
            return ("steel", *(name for name in brief_names if name != "metal"))
        if (kind == "EQUIPMENT" and words & _GRIP_TERMS and _weapon_type(words) in _METAL_WEAPON_TYPES
                and brief_names == ("leather",)):
            return ("metal", "leather")
        return brief_names

    entered = [name.strip().casefold() for name in re.split(r"[,/;]", material) if name.strip()]
    names = []
    named_metals = tuple(name for name in (_material_names(material, bow=bow) + brief_names) if name in _METALS)
    for field in entered:
        recognized = _material_names(field, bow=bow, creature=kind == "CREATURE")
        if recognized:
            if plate_equipment and recognized == ("metal",):
                names.append(named_metals[0] if named_metals else "steel")
            else:
                names.extend(recognized)
        elif plate_equipment and _words(field) & _PLATE:
            names.append(named_metals[0] if named_metals else "steel")
        else:
            names.append(field)
    if (kind == "EQUIPMENT" and words & _GRIP_TERMS and _weapon_type(words) in _METAL_WEAPON_TYPES
            and names == ["leather"]):
        names.insert(0, next((name for name in brief_names if name in _METALS), "metal"))
    return tuple(dict.fromkeys(names))

def _select(root, rows, keywords, preferred_usage="", require_match=False):
    ranked = []
    for row in rows:
        relative = row.get("output")
        if not isinstance(relative, str):
            continue
        path = _png_file(root, relative)
        if path is None or not path.is_relative_to(root / "texture_style_references"):
            continue
        overlap = len(keywords & _words(f"{row.get('subject', '')} {path.stem}"))
        if require_match and not overlap:
            continue
        score = (row.get("usage") != preferred_usage if preferred_usage else False, -overlap,
                 "equipment_archive_" in path.as_posix(), path.as_posix())
        ranked.append((score, path, row))
    return min(ranked, default=(None, None, None), key=lambda entry: entry[0])[1:]


def _equipment_view(words, view, category=None):
    if view != "AUTO":
        return view
    return "SIDE" if (category or _equipment_category(words)) == "boots" else "FRONT"


_CREATURE_POSE = (
    "Set a humanoid modeling subject in a neutral A-pose with both arms angled naturally down and away from "
    "the body, balanced legs, and relaxed hands. Use an anatomy-appropriate neutral rest stance for a "
    "non-humanoid, with its normal limbs visible and head and tail relaxed. Use the same rest pose and "
    "proportions from every camera. Treat any creature reference only as anatomy and material guidance."
)


def _oblique_concept_requested(kind, view, brief):
    if kind not in {"EQUIPMENT", "PROP", "ENVIRONMENT"} or view != "AUTO":
        return False
    angle = r"(?:three[\s-]+quarters?|tre[\s-]+quarti|3\s*/\s*4)"
    camera = r"(?:view|camera|angle|shot|inquadratura|vista|angolazione|prospettiva)"
    spacer = r"[\s-]+"
    return bool(re.search(rf"\b(?:{angle}{spacer}{camera}|{camera}{spacer}(?:a{spacer})?{angle})\b",
                          _positive_brief(brief), re.IGNORECASE))


def _camera(kind, subject_words, view, editing, equipment_category=None, *, oblique_concept=False):
    if kind == "SURFACE":
        return (
            "Create one opaque square 1x1 repeating diffuse tile from directly overhead. Fill the image with "
            "the material up to all four edges. Use even illumination and preserve clear local differences "
            "in material color and value, including local painted contact shadows and selective raised-edge highlights. "
            "Omit perspective, staged objects, backdrops, borders and scene-wide illumination gradients or cast shadows. "
            "Continue major patches and structures across corresponding opposite edges. "
            "The same features and colors must meet left-to-right and top-to-bottom, including the corners, "
            "without a visible join when copies are placed beside the tile."
        )
    if oblique_concept:
        return ("Use the requested oblique three-quarter camera so the subject reads in volume. "
                "Use the pose and crop specified in the brief or explicitly assigned to an image input.")
    if editing and view == "AUTO":
        return "Preserve the edit target's viewpoint, crop, framing and pose unless the user's request changes them."
    if kind == "EQUIPMENT" and (equipment_category or _equipment_category(subject_words)) == "gloves":
        view_name = {"AUTO": "the orthographic dorsal top with palm down",
                     "FRONT": "the orthographic dorsal top with palm down",
                     "TOP": "the straight-down orthographic dorsal view with palm down",
                     "SIDE": "a true 90-degree side view perpendicular to the dorsal master",
                     "BACK": "the orthographic palm view opposite the dorsal master"}[view]
        return f"Show a single complete glove from {view_name}. Keep the fingers and thumb individually readable."
    if kind == "EQUIPMENT" and (equipment_category or _equipment_category(subject_words)) == "boots":
        boot_view = _equipment_view(subject_words, view, equipment_category)
        if boot_view == "TOP":
            return "Show one complete boot directly overhead in orthographic projection. Keep the toe and opening readable."
        view_name = {"FRONT": "straight front", "SIDE": "true 90-degree side profile",
                     "BACK": "straight back"}[boot_view]
        return f"Show one complete boot in a {view_name} orthographic view, including the sole and entire shaft."
    view_name = {"AUTO": "the most informative orthographic master", "FRONT": "a straight orthographic front",
                 "SIDE": "a true orthographic 90-degree side", "BACK": "a straight orthographic back",
                 "TOP": "a straight-down orthographic top view"}[view]
    if kind == "CREATURE":
        return f"Show one complete creature from {view_name}. {_CREATURE_POSE}"
    return f"Show one complete 3D asset from {view_name}."


def _native_fit(root, words, view, category=None):
    if "boneworn" not in words:
        return None
    category = category or _equipment_category(words)
    effective_view = _equipment_view(words, view, category)
    if category == "gloves":
        folder = "long_gloves" if words & _LONG_GLOVES else "hand"
        file = {"FRONT": "left_back.png", "TOP": "left_back.png", "SIDE": "left_thumb_side.png",
                "BACK": "left_palm.png"}[effective_view]
        role = (
            "Native glove fit and hand depth only. This thumb-side study is oblique; use the requested true side camera."
            if effective_view == "SIDE" else
            "Native glove fit, hand proportions, pose and finger spacing."
        )
    else:
        if category == "boots":
            folder = "feet" if words & _SHORT_BOOTS else "tall_boots"
        else:
            folder = {"helmet": "head", "chest": "torso", "pauldrons": "shoulders", "pants": "legs"}.get(category)
            if category is None:
                folder = next((name for tokens, name in _FIT_SUBJECTS if words & tokens), None)
        if folder is None:
            return None
        file = {"FRONT": "front.png", "SIDE": "left.png", "BACK": "back.png", "TOP": "top.png"}[effective_view]
        role = "Native anatomy and fit proportions for the requested orthographic view."
    path = _png_file(root, _FIT / folder / file)
    return (path, role) if path else None


def _mud_reference(root, textures, keywords):
    """Use a hydrated mud diffuse whose sediment distribution matches the brief."""
    bed = {"riverbed", "streambed", "underwater", "fondale", "alveo"}
    bank = {"riverbank", "streambank", "river", "stream", "argine", "riva", "fiume", "ruscello"}
    pooled = {"puddle", "puddles", "pozza", "pozzanghera", "pozzanghere", "rutted", "ruts", "solchi"}
    if keywords & bed or {"river", "bottom"} <= keywords:
        preferred = (
            ("riverbottom", "Grain size and dark mineral sediment for the requested river bed."),
            ("rivermud", "Compacted river silt and muted earth transitions."),
        )
    elif keywords & pooled:
        preferred = (
            ("whroughgroundmud", "Contrast of smooth saturated silt and broken compacted clay on a rutted path."),
            ("whroughgroundwet", "Damp clod contours and variation in packed clay."),
        )
    elif keywords & bank:
        preferred = (
            ("rivermud", "Fine packed silt and damp earth value groups for the requested bank."),
            ("whroughgroundwet", "Compacted wet clay and locally grouped inclusions."),
        )
    else:
        preferred = (
            ("whroughgroundwet", "Medium-scale packed clay, distinct irregular clod edges and quieter damp patches."),
            ("rivermud", "Dark compacted sediment and localized material variation."),
            ("whroughgroundmud", "Smooth silt against medium-scale packed earth."),
        )

    rows = [row for row in textures if row.get("category") == "mud_riverbed"
            and row.get("usage") == "tile_candidate"
            and "/environment/textures/" in str(row.get("output", ""))]
    for stem, detail in preferred:
        matching = [row for row in rows if Path(row.get("output") or "").stem.casefold() == stem]
        path, _ = _select(root, matching, set())
        if path:
            scope = ("Use the mud's palette, sediment shapes and detail scale. Include moss, puddles and stones "
                     "only when they belong to the requested ground. Create a new arrangement.")
            return path, f"Native mud diffuse. {detail} {scope}"
    return None


def _surface_variant(root, textures, material, keywords, kind):
    group = "timber" if material == "wood" else material
    categories = _MATERIALS.get(group, ())
    for cues, stem in _SURFACE_VARIANTS.get(group, ()):
        if cues and not keywords.intersection(cues):
            continue
        matching = [row for row in textures if row.get("category") in categories
                    and Path(row.get("output") or "").stem.casefold() == stem]
        path, row = _select(root, matching, set())
        if path:
            name = material.replace("_", " ")
            role = f"Native {name} source. Match the color, surface structure and physical detail scale of the material."
            if kind == "SURFACE" and row.get("usage") != "tile_candidate":
                role += " Use this atlas only for its surface grain. Author a square tile with continuous edges."
            return path, role
    return None


def _material_reference(root, textures, material, keywords, kind, primary, equipment_category=None, shape_row=None):
    guide = ("Use the color and material response. Match wear only where it applies to the requested or approved "
             "surface condition. Keep the subject original.")
    if kind == "SURFACE" and material == "mud":
        return _mud_reference(root, textures, keywords)
    if kind == "SURFACE" and material in {"soil", "dirt"} and keywords & {"path", "trail", "sentiero"}:
        path, _ = _select(root, [row for row in textures if row.get("usage") == "tile_candidate"
                                 and row.get("member", "").endswith("/dirtpath01.dds")], keywords)
        if path:
            return path, ("Photo-derived dirt trail diffuse. Match physical scale, muted earth colors and contact "
                          "at creases and embedded fragments. Build an original tile with continuous edges.")
    if kind in {"SURFACE", "ENVIRONMENT"} or (kind == "PROP" and material in {"wood", "timber"}):
        variant = _surface_variant(root, textures, material, keywords, kind)
        if variant:
            return variant
    if kind == "PROP" and material == "fur" and keywords & {"pelt", "pelts", "pelliccia"}:
        pelts = [row for row in textures if row.get("category") == "fur"
                 and "pelt" in Path(row.get("output") or "").stem.casefold()]
        path, _ = _select(root, pelts, keywords)
        if path:
            return path, f"Native fur pelt. {guide}"
    if kind == "PROP" and material in _NAMED_PROP_METAL:
        filename, role = _NAMED_PROP_METAL[material]
        path = _png_file(root, f"texture_style_references/skyrim/png/materials/metal/{filename}")
        return (path, role) if path else None
    categories = _MATERIALS.get(material, (material.replace(" ", "_"),))
    category = (equipment_category or _equipment_category(keywords)) if kind == "EQUIPMENT" else None
    study = None
    if category == "pauldrons" and material == "steel" and (shape_row or {}).get("subject") == "Steel Armor shoulder detail":
        study = "steel_quiet_face.png"
    elif kind in {"PROP", "EQUIPMENT"} and material == "bronze":
        study = "bronze_quiet_face.png"
    if study:
        swatch = _png_file(root, f"texture_style_references/skyrim/png/studies/equipment/{study}")
        if swatch:
            return swatch, (f"Native {material} face swatch. Match its restrained color variation and wear scale. "
                            "Read the surface only; the new object's construction determines its edge lights and contact shadows.")
    if category:
        if category == "gloves" and material == "leather" and keywords & {"plain", "unarmored", "semplice"}:
            plain_glove = _png_file(root, "texture_style_references/skyrim/png/materials/leather/equipment_plain_leather_gloves.png")
            if plain_glove:
                return plain_glove, "Native leather diffuse for a plain glove. Use its painted tones, folds and dark seam contacts."
        if category == "gloves" and material == "leather" and primary and "boneworn" in keywords:
            glove = _png_file(root, _APPROVED["leather"])
            if glove:
                return glove, f"Approved project leather finish only. {guide}"
        if category == "gloves" and material == "iron" and not primary:
            detail = _png_file(root, _IRON_DETAIL)
            if detail:
                return detail, "Native iron detail. Match only the metal values and painted fastener contact where applicable."

        maps = set((shape_row or {}).get("resolved_color_maps", ()))
        exact = [row for row in textures if row.get("usage") == "equipment_atlas"
                 and row.get("member") in maps and row.get("category") in categories]
        path, _ = _select(root, exact, keywords)
        if path:
            return path, (f"Original {material} diffuse from the pictured equipment reference. Transfer its painted "
                          "value structure, material colors and scale of tonal variation. Use the surface regions "
                          "for this material, and read any requested secondary material in its own region when shown. "
                          "Ignore UV layout, identifiable motifs and wear outside the brief.")

        terms = _equipment_atlas_terms(keywords, category)
        for group in categories:
            matching = [
                row for row in textures if row.get("category") == group and row.get("usage") == "equipment_atlas"
                and terms & _words(f"{row.get('subject', '')} {Path(row.get('output') or '').stem}")
            ]
            plate_boots = []
            if material == "steel" and category == "boots" and keywords & {"plate", "plates", "piastra", "piastre"}:
                plate_boots = [
                    row for row in matching
                    if "nordplateboots" in str(row.get("member", "")).casefold()
                    or {"plate", "steel", "boots"} <= _words(str(row.get("output", "")))
                ]
            path, _ = _select(root, plate_boots, keywords | terms, preferred_usage="equipment_atlas")
            if path is None:
                path, _ = _select(root, matching, keywords | terms | {material}, preferred_usage="equipment_atlas")
            if path:
                scope = (
                    f"Use only the {material} areas for metal palette, broad painted values and light response. "
                    "Build a new design. The UV layout, engravings, lining and leather or fur from this atlas "
                    "are not framing or ornament references."
                    if material in _METALS else guide
                )
                return path, f"Native {material} {category} diffuse. {scope}"

        # A second material should only bring in a relevant reference. Start
        # with the corresponding region of the first atlas when present.
        if not primary:
            return None

    approved_name = "iron" if material == "steel" else material
    approved = _APPROVED.get(approved_name) if kind != "SURFACE" else None
    if primary and approved:
        path = _png_file(root, approved)
        if path:
            return path, f"Approved project {material} finish only. {guide}"

    if material == "wood" and kind in {"ENVIRONMENT", "SURFACE", "PROP"}:
        categories = ("timber_planks", "bark", "wood")
    expected = "tile_candidate" if kind == "SURFACE" else "equipment_atlas" if kind == "EQUIPMENT" else ""
    for category in categories:
        matching = [row for row in textures if row.get("category") == category and row.get("usage") != "creature_diffuse"]
        if kind == "SURFACE":
            matching = [
                row for row in matching if row.get("usage") == "tile_candidate"
                and "/environment/textures/" in str(row.get("output", ""))
            ]
        path, _ = _select(root, matching, keywords | _words(material), preferred_usage=expected)
        if path:
            return path, f"Native {material} diffuse only. {guide}"
    if approved:
        path = _png_file(root, approved)
        if path:
            return path, f"Approved project {material} finish only. {guide}"
    return None


def _equipment_shape(root, keywords, materials, view, category=None):
    category = category or _equipment_category(keywords)
    if category is None:
        return None, None

    categories = {"shoulders" if category == "pauldrons" else category}
    if category == "weapon":
        categories = {_weapon_type(keywords) or category}
    rows = [
        row for row in _catalog(root, "docs/art/references/skyrim-equipment-mesh-views.json")
        if row.get("usage") == "equipment_shape" and row.get("category") in categories
    ]
    if category == "pauldrons" and not rows:
        rows = [
            row for row in _catalog(root, "docs/art/references/skyrim-equipment-mesh-views.json")
            if row.get("usage") == "equipment_shape" and row.get("category") == "chest"
        ]
    if rows and materials:
        material = materials[0]
        matching = [
            row for row in rows
            if material in _words(f"{row.get('material', '')} {row.get('subject', '')} {row.get('output', '')}")
        ]
        if matching:
            rows = matching
        elif category in _ARMOR_ATLAS_TERMS and material in _METALS and material not in {"iron", "steel"}:
            return None, None

    view_words = {"FRONT": {"front"}, "SIDE": {"side", "profile", "left", "right"},
                  "BACK": {"back", "rear"}, "TOP": {"top", "overhead"}}[_equipment_view(keywords, view, category)]
    matching = [
        row for row in rows
        if view_words & _words(f"{row.get('view', '')} {row.get('camera', '')}")
    ]
    if category == "gloves" and keywords & _GLOVES:
        keywords = keywords | {"glove", "gloves"}
    path, row = _select(root, matching or rows, keywords)
    if path:
        role = ("Native in-game construction study. Read the part scale, assembly and where planes turn. "
                "Design original proportions, fittings and motifs in the requested camera. "
                "The separate diffuse or detail reference governs color, wear and painted lighting.")
        if category == "chest":
            role += " Read only the torso from collar to waist. Exclude sleeves, shoulder pieces and lower armor unless requested."
        if category == "pauldrons":
            role += " Isolate the shoulder piece. Read the neighboring garment only as construction context."
        return (path, role), row
    return None, None


def _creature_phrase(query, name):
    tokens = _tokens(name)
    position = query.find(f" {' '.join(tokens)} ") if tokens else -1
    return (len(tokens), -position) if position >= 0 else (0, 0)


def _creature_query(text):
    query = f" {' '.join(_tokens(text))} "
    return re.sub(r"\b(?:non|not) (?:humanoid|umanoide)\b", "", query)


def _creature_shape(root, shapes, subject, primary_subject, view, *, bare_skin=False):
    query = _creature_query(subject)
    primary = _creature_query(primary_subject)
    family_matches = [
        (_creature_phrase(primary, term), _creature_phrase(query, term), family)
        for family, aliases in _CREATURE_FAMILIES.items()
        for term in aliases
        if _creature_phrase(query, term)[0]
    ]
    family = max(family_matches, default=((0, 0), (0, 0), ""))[2]
    view_terms = {"AUTO": set(), "FRONT": {"front"}, "SIDE": {"side", "profile", "left", "right"},
                  "BACK": {"back", "rear"}, "TOP": {"top", "overhead"}}[view]
    expanded = _catalog(root, "docs/art/references/skyrim-creature-mesh-views.json")
    ranked = []
    for row in [*expanded, *shapes]:
        if row.get("usage") != "creature_shape":
            continue
        relative = row.get("output")
        if not isinstance(relative, str):
            continue
        category = row.get("category", "")
        labels = {row[key] for key in ("subject", "race", "variant")
                  if isinstance(row.get(key), str) and row[key]}
        options = set(labels)
        race = row.get("race", "")
        name = row.get("subject", "")
        if race and name.startswith(f"{race}_"):
            labels.add(name.removeprefix(f"{race}_"))
            options.update(labels)
        silhouette = row.get("silhouette_id", "")
        if silhouette and not silhouette.startswith("shared_"):
            options.add(silhouette)
        known_names = {tuple(_tokens(label)) for label in options}
        for group in _CREATURE_NAMES:
            if any(tuple(_tokens(name)) in known_names for name in group):
                options.update(group)
        if isinstance(row.get("aliases"), list):
            options.update(name for name in row["aliases"] if isinstance(name, str))
        primary_score = max((_creature_phrase(primary, name) for name in options), default=(0, 0))
        prompt_score = max((_creature_phrase(query, name) for name in options), default=(0, 0))
        skin_needs_named_anatomy = bare_skin and category in {"humanoid", "wildlife"}
        if not prompt_score[0] and (not family or family != category or skin_needs_named_anatomy):
            continue
        own_prompt_score = max((_creature_phrase(query, label) for label in labels), default=(0, 0))
        camera = _words(f"{row.get('camera', '')} {row.get('view', '')}")
        score = (primary_score, prompt_score, own_prompt_score, category == family,
                 row.get("scope", "full_body") == "full_body", bool(view_terms & camera),
                 row.get("subject") == _CREATURE_DEFAULTS.get(category))
        ranked.append((score, relative, row))
    seen = set()
    for _, relative, row in sorted(ranked, key=lambda selection: selection[0], reverse=True):
        if relative in seen:
            continue
        seen.add(relative)
        path = _png_file(root, relative)
        if path and path.is_relative_to(root / "texture_style_references"):
            return path, row
    return None, None


def _creature_color_map(path):
    return path.replace("\\", "/").casefold().removesuffix(".dds").removesuffix(".png")


def _creature_skin_reference(root, textures, subject, shape):
    words = _words(subject)
    category = shape.get("category", "")
    exact = [shape.get("subject"), shape.get("silhouette_id"), shape.get("race")]
    if category == "wildlife" or words & _CREATURE_FAMILIES["wildlife"]:
        exact.append("horker")
    elif category in {"humanoid", "undead"} or words & _CREATURE_FAMILIES["humanoid"]:
        exact.append("hagraven")
    for name in dict.fromkeys(exact):
        if name not in _CREATURE_SKIN_REGIONS:
            continue
        diffuse, _ = _select(root, [row for row in textures if row.get("usage") == "creature_diffuse"
                                    and row.get("subject") == name], _words(name))
        if diffuse:
            bounds, detail = _CREATURE_SKIN_REGIONS[name]
            return diffuse, (f"Native creature skin material study. Read the skin at atlas pixel bounds {bounds} "
                             f"(left, top, right, bottom) only. {detail} Take skin thickness, pigment, hair and "
                             "wear from the brief. Borrow no anatomy, other atlas regions or equipment from this image.")
    return None


def _creature_references(root, shapes, textures, subject, primary_subject, materials, view, editing):
    skin = "skin" in materials
    shape, row = _creature_shape(root, shapes, subject, primary_subject, view, bare_skin=skin)
    references = []
    if not shape:
        skin_reference = _creature_skin_reference(root, textures, subject, {}) if skin else None
        return ([skin_reference], "skin") if skin_reference else (references, None)
    if not (editing and view == "AUTO"):
        role = (
            "Clothed anatomy context. Use the exposed proportions only and design original equipment and surface details."
            if row.get("scope") == "outfit_context" else
            "Anatomical construction and proportions only. Design an original creature with its own surface details."
        )
        references.append((shape, f"{role} Follow the requested camera and modeling rest pose."))
    if skin:
        skin_reference = _creature_skin_reference(root, textures, subject, row)
        if skin_reference:
            references.append(skin_reference)
            return references, "skin"
    keywords = _words(row.get("subject", ""))
    native_materials = {
        "wildlife": {"fur"},
        "arthropod": {"chitin"},
        "undead": {"bone"} if "skeleton" in keywords else set(),
    }.get(row.get("category"), set())
    native_material = next((name for name in materials if name in native_materials), None)
    diffuse = None
    if not materials or native_material:
        members = {_creature_color_map(member) for member in row.get("resolved_color_maps", []) if member}
        creature_diffuses = [item for item in textures if item.get("usage") == "creature_diffuse"]
        matching = [item for item in creature_diffuses if _creature_color_map(item.get("member") or "") in members]
        fallback = [item for item in creature_diffuses if item.get("subject") == row.get("subject")]
        diffuse, _ = _select(root, matching, keywords)
        if not diffuse:
            diffuse, _ = _select(root, fallback, keywords)
        if diffuse and diffuse != shape:
            references.append((diffuse, "Creature diffuse. Match surface values and material character only."))
    return references, native_material if diffuse else None


def _references(root, kind, subject, materials, view, editing, equipment_category=None, *,
                primary_subject="", oblique_concept=False):
    keywords = _words(_positive_brief(subject))
    textures = _catalog(root, "docs/art/references/skyrim-textures.csv", as_csv=True)
    shapes = _catalog(root, "docs/art/references/skyrim-mesh-views.json")
    references = []
    warnings = []
    equipment_row = None

    if kind == "EQUIPMENT" and not (editing and view == "AUTO"):
        fit = _native_fit(root, keywords, view, equipment_category)
        if fit:
            references.append(fit)
        shape, equipment_row = _equipment_shape(root, keywords, materials, view, equipment_category)
        if shape:
            references.append(shape)
    elif kind == "CREATURE":
        creature_references, native_material = _creature_references(
            root, shapes, textures, subject, primary_subject, materials, view, editing,
        )
        references.extend(creature_references)
        materials = tuple(name for name in materials if name != native_material)
    elif (kind in {"ENVIRONMENT", "PROP"} and not (editing and view == "AUTO")
          and not (kind == "PROP" and oblique_concept)):
        shape_categories = next((names for words, names in _ENVIRONMENT_SHAPES if words & keywords), set())
        if shape_categories:
            shape, _ = _select(
                root, [row for row in shapes if row.get("usage") == "environment_shape"
                       and row.get("category") in shape_categories],
                keywords,
            )
            if shape:
                references.append((shape, "Construction and broad proportions only. Use the requested camera."))

    for index, material in enumerate(materials):
        reference = _material_reference(root, textures, material, keywords, kind, primary=index == 0,
                                        equipment_category=equipment_category, shape_row=equipment_row)
        if reference:
            if all(reference[0] != path for path, _ in references):
                references.append(reference)
        elif not (kind == "EQUIPMENT" and equipment_category and index > 0 and references):
            warnings.append(f"No indexed visual reference matches {material}.")
    if kind == "EQUIPMENT" and not references:
        warnings.append("Set the equipment material or attach a matching visual reference.")
    if kind == "SURFACE" and not materials:
        warnings.append("Set the surface material or attach a diffuse reference.")
    return tuple(references), tuple(warnings)


def _image_kind(kind):
    kind = (kind or "CUSTOM").upper()
    if kind not in _KINDS:
        raise ValueError("Choose a supported image type.")
    return kind


def _image_view(view):
    view = {"MASTER": "AUTO", "PROFILE": "SIDE"}.get(view.upper(), view.upper())
    if view not in _VIEWS:
        raise ValueError("Choose Auto, Front, Side, Back or Top.")
    return view


def resolve_visual_inputs(root, *, kind, subject="", material="", view="AUTO", brief=""):
    """Resolve the camera and local PNG inputs without loading instruction documents."""
    kind = _image_kind(kind)
    if kind == "CUSTOM":
        return "", (), ()
    view = _image_view(view)
    root = _find_root(root)
    subject = subject.strip()
    lookup = f"{subject}\n{brief.strip()}".strip()
    category = _first_equipment_category(subject, brief) if kind == "EQUIPMENT" else None
    materials = _materials(material.strip(), lookup, kind, category)
    oblique_concept = _oblique_concept_requested(kind, view, lookup)
    camera = _camera(kind, _words(lookup), view, False, category, oblique_concept=oblique_concept)
    if root is None:
        return camera, (), ("Set Project Folder to use authored style and visual references.",)
    references, warnings = _references(root, kind, lookup, materials, view, False, category,
                                       primary_subject=subject, oblique_concept=oblique_concept)
    return camera, references, warnings


def build_context(root, *, kind, subject="", material="", view="AUTO", editing=False, brief="", auto_references=True):
    """Resolve the requested image contract and project-owned local inputs."""
    import tomllib

    kind = _image_kind(kind)
    if kind == "CUSTOM":
        return ProjectContext("")
    view = _image_view(view)
    root = _find_root(root)
    subject = subject.strip()
    lookup = f"{subject}\n{brief.strip()}".strip()
    equipment_category = _first_equipment_category(subject, brief) if kind == "EQUIPMENT" else None
    material_names = _materials(material.strip(), lookup, kind, equipment_category)
    oblique_concept = _oblique_concept_requested(kind, view, lookup)
    camera = _camera(kind, _words(lookup), view, editing, equipment_category, oblique_concept=oblique_concept)
    output = "Generate exactly one image and one view, free of labels, contact sheets and split panels."
    if kind != "SURFACE" and not editing and not oblique_concept:
        output += " Leave clear margins and show the whole subject."
    instructions = "\n".join((output, camera))
    fallback = "\n".join((_MICRODETAIL, _SURFACE_CONDITION))
    if root is None:
        return ProjectContext(f"{instructions}\n{fallback}", warnings=(
            "Set Project Folder to use authored style and visual references.",))

    try:
        plate_equipment = (
            kind == "EQUIPMENT"
            and bool({"metal", *_METALS}.intersection(material_names))
            and bool(_words(f"{lookup}\n{material}") & (_PLATE | {"breastplate", "cuirass", "pettorale"}))
        )
        round_vessel = kind == "PROP" and bool(_words(_positive_brief(lookup)) & _VESSEL_TERMS)
        guidance = _project_guidance(root, kind, material_names, editing, equipment_category, plate_equipment,
                                     oblique_concept=oblique_concept, round_vessel=round_vessel)
        refs, warnings = (), ()
        if auto_references:
            refs, warnings = _references(root, kind, lookup, material_names, view, editing, equipment_category,
                                         primary_subject=subject, oblique_concept=oblique_concept)
    except (OSError, UnicodeError, csv.Error, json.JSONDecodeError, tomllib.TOMLDecodeError):
        raise ValueError("The configured project's image guidance or reference index could not be read.") from None
    if guidance:
        instructions += (
            "\n\nApply the project art guidance below. Follow the selected camera above and honor explicit brief "
            "directions for surface condition. The AI Pipeline image rules give project framing and background "
            "defaults for details the brief leaves open.\n\n" + guidance
        )
    else:
        instructions += "\n\n" + fallback
    return ProjectContext(instructions, refs, warnings)
