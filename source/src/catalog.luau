-- Perpetuity | Story Mode world data for GTA VI 1.0.2.1.
-- Model IDs and reference elevations checked against VISE 64e08a1, plugins/vise-menu/src/
-- ped_catalog_data.hpp (ACDevkit/Kerosene) and world_poi_catalog.hpp (shyncf-source).
-- These are references to the player's installed game. Nothing is streamed from a server.
-- Keep hashes as strings. Luau numbers lose precision for these 64-bit values.
-- Models are assigned to leader, guard and member roles. PTT and unaffiliated sites use stand-ins.
-- Names are original pools for fictional characters, independent of gameplay stats.
local Catalog = {
    player = "Crew",
    nameRanges = {15,25,40,60},
    nameSizes = {70,80,90,100,110,120,130},
    nameHeights = {-20,-10,0,10,20,30,40,50,60},
    members = {
        ["0x99AAB817C549B47E"]="Polilla", -- g_m_m_polillanegra_01
        ["0xA7612A347C55134D"]="Polilla", -- g_m_m_polillanegra_02
        ["0xDB2B16EA614DF668"]="PTT", -- g_m_m_fap_00
        -- Native PTT compound models missing from the director's spawn catalog.
        ["0x7BF0A84891A9A1CD"]="PTT",
        ["0x304BA43AF11FFCD4"]="PTT",
        ["0xCD6D751BA0862BF7"]="PTT",
    },
    rivals = { "S4S", "M7", "Kingfishers", "FinalChapter", "Kolt", "Polilla", "PTT", "Guardia", "Independent" },
    groups = {
        Vacant = { label = "Vacant" },
        S4S = {
            label = "San4San", profile = "S4S    /    Haitian street gang    /    La Perle",
            models = {
                "0xAC15C475079DB8C2", -- g_m_m_san4san_ldr_00  -- vise-validate: model-hash
                "0xB878414F80DF5B42", -- g_m_m_san4san_grd_00  -- vise-validate: model-hash
                "0xBC50B64D025B33B9", -- g_m_m_san4san_00  -- vise-validate: model-hash
                "0x9F0F8592F1316C90", -- g_m_m_san4san_cooks_00  -- vise-validate: model-hash
            },
            first = {
                "Jean", "Andre", "Kervens", "Wesley", "Fabrice", "Yves", "Rony", "Wilner",
                "Frantz", "Marcel", "Jocelyn", "Jude", "Mickael", "Stevens", "Jimmy", "Edner",
                "David", "Emmanuel", "Anthony", "Michel", "Wilson", "Junior", "Mackenson", "Dany",
                "Ricardo", "Chris", "Carl", "Fritz", "Jean-Luc", "Patrick", "Marlon", "Luckner",
                "Samuel", "James", "Wyclef", "Lionel", "Noah", "Jeff", "Jeremie", "Maxime",
            },
            last = {
                "Pierre", "Jean", "Louis", "Joseph", "Charles", "Baptiste", "Michel", "Etienne",
                "Augustin", "Francois", "Jacques", "Laurent", "Desir", "Saintil", "Philippe", "Toussaint",
                "Alexis", "Jean-Baptiste", "Paul", "Bonhomme", "Pierre-Louis", "Guillaume", "Noel", "Antoine",
                "Dumont", "Dorsainvil", "Theodore", "Jean-Pierre", "Denis", "Voltaire", "Delva", "Lafleur",
                "Belizaire", "Casseus", "Chery", "Moise", "Celestin", "Fleurant", "Edouard", "Dorvil",
            },
        },
        M7 = {
            label = "M7", profile = "Salvadoran street gang    /    Hamlet",
            models = {
                "0x3A9068264B217056", -- g_m_m_m7mara_ldr_00  -- vise-validate: model-hash
                "0x6EE1534010E24B98", -- g_m_m_m7mara_grd_00  -- vise-validate: model-hash
                "0x738D7DEA1347CCC9", -- g_m_m_m7mara_00  -- vise-validate: model-hash
                "0x704825B738D59AD6", -- g_m_m_m7mara_01  -- vise-validate: model-hash
            },
            first = {
                "Javier", "Mateo", "Cristian", "Luis", "Adrian", "Andres", "Jorge", "Nicolas",
                "Sebastian", "Marco", "Enrique", "Hector", "Raul", "Emilio", "Julian", "Diego",
                "Alejandro", "Kevin", "Fabian", "Ruben", "Manuel", "Esteban", "Daniel", "Angel",
                "Eduardo", "Rafael", "Josue", "Victor", "Oscar", "Pablo", "Ricardo", "Miguel",
                "Gabriel", "David", "Santiago", "Roberto", "Carlos", "Ivan", "Fernando", "Tomas",
            },
            last = {
                "Rivera", "Mendoza", "Vargas", "Ramos", "Delgado", "Cabrera", "Ruiz", "Medina",
                "Navarro", "Ortiz", "Cruz", "Serrano", "Guzman", "Morales", "Silva", "Castillo",
                "Velasquez", "Vega", "Figueroa", "Rojas", "Acosta", "Rosales", "Torres", "Campos",
                "Herrera", "Gomez", "Soto", "Jimenez", "Padilla", "Salazar", "Pena", "Santana",
                "Flores", "Molina", "Paredes", "Ponce", "Estrada", "Solis", "Garcia", "Reyes",
            },
        },
        Kingfishers = {
            label = "Kingfishers", profile = "Smuggling gang    /    Grassrivers",
            models = {
                "0x259B29E87849AFEE", -- g_m_m_kingfishers_ldr_00  -- vise-validate: model-hash
                "0x9BF5447492AEEFE2", -- g_m_m_kingfishers_grd_00  -- vise-validate: model-hash
                "0xC6781EFA67D2DAE7", -- g_m_m_kingfishers_00  -- vise-validate: model-hash
            },
            first = {
                "Levi", "Clay", "Wayne", "Elliott", "Blake", "Luke", "Austin", "Malcolm",
                "Brandon", "Travis", "Hugo", "Jared", "Seth", "Isaac", "Emmett", "Evan",
                "Walker", "Leo", "Omar", "Rhett", "Calvin", "Jesse", "Shane", "Dylan",
            },
            last = {
                "Holland", "Mercer", "Miller", "Landry", "Dunn", "King", "Foster", "Santos",
                "Ford", "Calhoun", "Whitaker", "Campbell", "Moss", "Pierce", "Conrad", "Parker",
                "Bishop", "Mack", "Porter", "Aguilar", "Baxter", "Holmes", "Roy", "Sawyer",
            },
        },
        FinalChapter = {
            label = "Final Chapter", profile = "Motorcycle club    /    Ambrosia",
            models = {
                "0x82CE64EDB982F29B", -- g_m_m_finalchapter_ldr_00  -- vise-validate: model-hash
                "0x760B47539CCB62EF", -- g_m_m_finalchapter_grd_00  -- vise-validate: model-hash
                "0xF409F72CEE49EDE6", -- g_m_m_finalchapter_00  -- vise-validate: model-hash
            },
            first = {
                "Cole", "Logan", "Bryce", "Dean", "Tyler", "Aaron", "Jace", "Connor",
                "Gavin", "Russell", "Alex", "Trevor", "Ethan", "Max", "Kyle", "Derrick",
                "Brady", "Brian", "Jackson", "Cody", "Jonah", "Zachary", "Roman", "Brent",
            },
            last = {
                "Hale", "Vance", "Hendrix", "Larson", "Hayden", "Ramsey", "Reed", "Ward",
                "Steele", "Graham", "Higgins", "Knox", "Nolan", "Burke", "Murphy", "Walsh",
                "Oliver", "Reeves", "Fletcher", "Bradley", "Carver", "Edwards", "Ortiz", "Lane",
            },
        },
        Kolt = {
            label = "Kolt & Associates", profile = "Criminal clan    /    Port Gellhorn",
            models = {
                "0x28A737E2064ED4DC", -- g_m_m_koltandassoc_ldr_00  -- vise-validate: model-hash
                "0x575AB5E9B00466E4", -- g_m_m_koltandassoc_grd_00  -- vise-validate: model-hash
                "0xBC9FF63ECE77DB3C", -- g_m_m_koltandassoc_00  -- vise-validate: model-hash
            },
            first = {"Grant", "Eli", "Raymond", "Wesley", "Craig", "Thomas", "Victor", "Oscar", "Ryan", "Ben", "Aaron", "Everett", "Louis", "Blake", "Warren", "Mason", "Leo", "Connor", "Everett", "Sean"},
            last = {"Roth", "Keane", "Weiss", "Lang", "Kingston", "Hoffman", "Decker", "West", "Boyd", "Logan", "Clay", "Bell", "Greer", "Morales", "Grant", "Fields", "Klein", "Archer", "Walsh", "Dunn"},
        },
        Polilla = {
            label = "La Polilla Negra", profile = "Colombian cartel    /    Mariana County",
            models = {
                "0x7905F33CCFC2E4E3", -- g_m_m_polillanegra_ldr_00  -- vise-validate: model-hash
                "0xE3A74C7B8720055E", -- g_m_m_polillanegra_grd_00  -- vise-validate: model-hash
                "0xB71CA950F8EADFE5", -- g_m_m_polillanegra_00  -- vise-validate: model-hash
            },
            first = {"Daniel", "Joaquin", "Luis", "Nicolas", "Jose", "Mario", "Orlando", "Rafael", "Kevin", "Andres", "Edgar", "Axel", "Saul", "Julio", "Emmanuel", "Hugo", "Mateo", "Oscar", "Abel", "David"},
            last = {"Vega", "Diaz", "Cruz", "Navarro", "Flores", "Ruiz", "Paz", "Vasquez", "Molina", "Mejia", "Ortiz", "Montes", "Santos", "Salas", "Franco", "Reyes", "Vera", "Bravo", "Soto", "Solis"},
        },
        PTT = {
            label = "PTT Youngin$", profile = "Street gang    /    Southside",
            models = {
                "0x724ABB11BF7F968F", -- g_m_m_cashcity_00  -- vise-validate: model-hash
                "0x206AF37D527CB3E0", -- g_m_m_fap_01  -- vise-validate: model-hash
                "0x344FA2B9A6AEA164", -- g_m_m_fap_02  -- vise-validate: model-hash
            },
            first = {"Micah", "Terrence", "Bryce", "Trey", "Darnell", "Terrell", "Roman", "Isaiah", "Elijah", "DeAndre", "Chris", "Corey", "Tyler", "Darius", "Caleb", "Tyrell", "Camden", "Sean", "Malcolm", "Jay"},
            last = {"Banks", "Wilson", "Jones", "Reed", "Williams", "Ellis", "Parker", "Gaines", "Barnes", "Lawson", "Taylor", "Robinson", "Young", "Pierre", "Wallace", "Blake", "Davis", "Grant", "Brown", "Brooks"},
        },
        Guardia = {
            label = "Guardia Brothers", profile = "Cuban mob    /    Little Cuba and Balsero",
            models = {
                "0xAD1E45F84BBCB6C0", -- g_m_m_guardia_ldr_00  -- vise-validate: model-hash
                "0x47A40FB31D871395", -- g_m_m_guardia_grd_00  -- vise-validate: model-hash
                "0x3A978560BD62CDE3", -- g_m_m_guardia_00  -- vise-validate: model-hash
            },
            first = {"Ivan", "Emilio", "Ruben", "Joel", "Carlos", "Diego", "Fernando", "Juan", "Sebastian", "Luca", "Mario", "Mateo", "Jose", "Gael", "Eric", "Martin", "Cristian", "Alex", "Daniel", "Xavier"},
            last = {"Ortiz", "Salazar", "Velez", "Morales", "Torres", "Estrada", "Ruiz", "Castro", "Pacheco", "Delgado", "Andrade", "Correa", "Martinez", "Suarez", "Ayala", "Aguirre", "Campos", "Arias", "Blanco", "Rivas"},
        },
        Independent = {
            label = "Other Criminals", profile = "Unaffiliated crews across Leonida",
            models = {
                "0xE530E201D561E896", -- g_m_m_cmp_ccart_00  -- vise-validate: model-hash
                "0x0E84B9588F32D6CF", -- g_m_m_cmp_chop_grd_00  -- vise-validate: model-hash
                "0x8B26CEBE69D22564", -- g_m_m_cmp_indwg_00  -- vise-validate: model-hash
            },
            first = {"Ari", "Ben", "Kai", "Ruben", "RJ", "Tom", "Isaac", "Alex", "Luca", "Caleb", "Dean", "Daniel", "Felix", "Damon", "Kenny", "Hector", "Ian", "Jordan", "Brian", "Vic"},
            last = {"Patel", "Hart", "Rivers", "Park", "Brooks", "Shaffer", "White", "Cruz", "Ali", "Wu", "Tran", "Chen", "Smith", "Adams", "Myers", "Castro", "Reed", "Jones", "Connor", "Hall"},
        },
        Crew = {
            label = "Your crew", profile = "Your operation network",
            models = {
                "0xF469F100A0C99134", -- a_m_x_aa_criminalcity_casual_mixed_mid_00  -- vise-validate: model-hash
                "0x2D0764B63AE0CB7E", -- a_m_y_aa_streetwear_casual_mixed_mid_00  -- vise-validate: model-hash
                "0xCB497456903293DE", -- a_m_x_aa_hiphop_casual_mixed_mid_00  -- vise-validate: model-hash
                "0xBE87B459DB325423", -- a_m_y_aa_criminalinnercity_casual_mixed_low_00  -- vise-validate: model-hash
                "0x7C560DE7DD8B77C6", -- a_m_x_aa_streetartist_casual_mixed_mid_00  -- vise-validate: model-hash
                "0xF1B508C8730603AF", -- a_m_y_aa_skatewear_casual_mixed_mid_00  -- vise-validate: model-hash
                "0xBDA922EA28C10A17", -- a_m_x_aa_criminalcitycrime_casual_mixed_mid_00  -- vise-validate: model-hash
            },
            legacy = {
                "0x4C526F3BBA2D8444", -- s_m_x_privatesecuritybodyguard_00  -- vise-validate: model-hash
                "0x416BE529F9324D33", -- s_m_x_aa_privatesecurityhigh_00  -- vise-validate: model-hash
                "0xB6652B39F971B7F6", -- s_m_x_di_privatesecurity_00  -- vise-validate: model-hash
            },
            first = {
                "Nick", "Jamal", "Leo", "Rico", "Kai", "Ben", "Marco", "Marcus",
                "Micah", "Felix", "Reggie", "Josh", "Ryan", "Sean", "Tony", "Drew",
                "Jae", "Russ", "Joel", "Liam", "Caleb", "Nate", "Eli", "Owen",
            },
            last = {
                "Reyes", "Bennett", "Wallace", "Clark", "Grant", "Lam", "Patel", "Morgan",
                "Lin", "Baker", "Diaz", "Payne", "Silva", "Nguyen", "Rogers", "Lopez",
                "Park", "Chen", "Glover", "Freeman", "Martin", "Velez", "Perry", "Frank",
            },
        },
    },
    -- Stable indices from gta-6-map.com/category/illegal-operations. Slot 14
    -- is reserved for existing campaigns and never participates in gameplay.
    -- Compound program IDs matched by authored positions within 15 m. Backroom has no confirmed match.
    -- Z starts at the nearest catalog elevation. The director samples terrain on approach.
    siteCount = 38,
    sites = {
        { label = "Casa Guardia", compound = 0x2163727E, x = -1127.6, y = 389.3, z = 8, owner = "Guardia", rate = 95 }, -- /place/casa-guardia | elevation reference 8m away
        { label = "Cigar Import Front", compound = 0x61D8ECE9, storefront = "Palmis Liquor", x = -1065, y = 1258.8, z = 6, owner = "Independent", rate = 75 }, -- /place/cigar-import-front | elevation reference 8m away
        { label = "Illegal Sneaker Trade", compound = 0x8D415898, x = -995.6, y = 1490.6, z = 5.5, owner = "S4S", rate = 110 }, -- /place/illegal-sneaker-trade | elevation reference 6m away
        { label = "JanJak's Garage", compound = 0x0199CF00, x = -1263.9, y = 1202.3, z = 5.5, owner = "S4S", rate = 90 }, -- /place/janjaks-garage | elevation reference 7m away
        { label = "Kamar Devon Community Center", compound = 0xCBC14F15, x = -1680.6, y = -1968.8, z = 13.6, owner = "PTT", rate = 125 }, -- /place/kamar-devon-community-center | elevation reference 18m away
        { label = "La Perle Trap House", compound = 0x67370147, x = -783.2, y = 1707.5, z = 4.8, owner = "S4S", rate = 105 }, -- /place/la-perle-trap-house | elevation reference 4m away
        { label = "Leonida Carrier Warehouse", compound = 0x5FE3C3EA, x = -2341.3, y = 692.8, z = 4.5, owner = "Independent", rate = 85 }, -- /place/leonida-carrier-warehouse | elevation reference 6m away
        { label = "Parlor Apartments", compound = 0x0C5EAB74, x = -1333.2, y = 699.4, z = 4, owner = "S4S", rate = 120 }, -- /place/parlor-apartments | elevation reference 7m away
        { label = "Saber Shipping Facility", compound = 0xAE6567C4, x = -1537, y = 579.3, z = 4.4, owner = "Guardia", rate = 100 }, -- /place/saber-shipping-facility | elevation reference 28m away
        { label = "Saber Shipping Yard", compound = 0xF7CAB3C1, x = -1417.7, y = 181.4, z = 3.5, owner = "Guardia", rate = 80 }, -- /place/saber-shipping-yard | elevation reference 6m away
        { label = "Slator Towing Inc", compound = 0x28173BC2, x = -1426.6, y = -1343.4, z = 4.9, owner = "Independent", rate = 115 }, -- /place/slator-towing-inc | elevation reference 2m away
        { label = "Sound4Sound Studio", compound = 0xAE66D898, x = -390, y = 1920.5, z = 3.6, owner = "S4S", rate = 95 }, -- /place/sound4sound-studio | elevation reference 20m away
        { label = "Southside Trap House", compound = 0x889F3695, x = -1713.2, y = -2158.6, z = 7.5, owner = "PTT", rate = 75 }, -- /place/southside-trap-house | elevation reference 7m away
        { label = "Backroom Weed Front", retired = true, x = -6330.2, y = 3286.8, z = 5.8, owner = "Independent", rate = 110 }, -- /place/backroom-weed-front | elevation reference 6m away
        { label = "Brooks Boatworks", compound = 0x8D5605C5, x = -6548, y = 4338.2, z = 3.5, owner = "Kolt", rate = 90 }, -- /place/brooks-boatworks | elevation reference 49m away
        { label = "June Warehouse", compound = 0xE0937F4B, x = -6492.8, y = 3557.9, z = 4.3, owner = "Kolt", rate = 125 }, -- /place/june-warehouse | elevation reference 7m away
        { label = "Kingpin Bowling", compound = 0xAB25EE93, x = -6380.4, y = 3215.5, z = 4.2, owner = "Kolt", rate = 105 }, -- /place/kingpin-bowling | elevation reference 8m away
        { label = "La Cascara Motel", compound = 0xD07A0139, x = -6853.4, y = 3958.9, z = 5.7, owner = "Kolt", rate = 85 }, -- /place/la-cascara-motel | elevation reference 10m away
        { label = "Stash House", compound = 0x4A01380E, x = -6355.4, y = 4324.6, z = 13.3, owner = "Kolt", rate = 120 }, -- /place/stash-house | elevation reference 5m away
        { label = "Fishing Shacks", compound = 0x2E7A0F25, x = -4497.9, y = -4433.2, z = 4.4, owner = "Kingfishers", rate = 100 }, -- /place/fishing-shacks | named venue 7m away
        { label = "Manatee Motel", compound = 0x0043448F, x = -3008.1, y = -4114.9, z = 3, owner = "Kingfishers", rate = 80 }, -- /place/manatee-hotel | elevation reference 9m away
        { label = "Mill Station Radar Base", compound = 0xC6168629, x = -4941.5, y = -2545.4, z = 3, owner = "Independent", rate = 115 }, -- /place/mill-station-radar-base | elevation reference 10m away
        { label = "Sunrise RV Park", compound = 0x96C8A5C5, x = -3473.7, y = -4487.4, z = 3, owner = "Kingfishers", rate = 95 }, -- /place/sunrise-rv-park | elevation reference 9m away
        { label = "Chatfield Storage & Logistics", compound = 0xC41C3DEF, x = 124.9, y = 359.2, z = 7.5, owner = "Independent", rate = 75 }, -- /place/chatfield-storage-and-logistics | elevation reference 19m away
        { label = "Ocean Beach Lab", compound = 0x865FF13B, x = 1814, y = 602.5, z = 4.5, owner = "Independent", rate = 110 }, -- /place/ocean-beach-lab | elevation reference 10m away
        { label = "Vespucci Mansion", compound = 0x4058221E, x = 495.5, y = 1212.7, z = 3, owner = "Independent", rate = 90 }, -- /place/vespucci-mansion | elevation reference 6m away
        { label = "Biker Hideout", compound = 0x1DFA8E0E, x = -2012.4, y = 3915.4, z = 25.8, owner = "FinalChapter", rate = 125 }, -- /place/biker-hideout | elevation reference 9m away
        { label = "Farm Fix Meth Lab", compound = 0x43CBEA22, x = -1196.8, y = 3721.2, z = 35.4, owner = "FinalChapter", rate = 105 }, -- /place/fam-fix-meth-lab | elevation reference 8m away
        { label = "Hog Stars Garage", compound = 0x9571600D, x = -2763.5, y = 4062.6, z = 23.6, owner = "FinalChapter", rate = 85 }, -- /place/hog-stars-garage | elevation reference 8m away
        { label = "Irons Building Supply", compound = 0x7BDF2CA6, x = -3017.3, y = 3963.1, z = 25.4, owner = "FinalChapter", rate = 120 }, -- /place/irons-building-supply | elevation reference 6m away
        { label = "Exotic Animals Front", compound = 0x02FF4AE9, x = -2453.3, y = -5979.6, z = 4.4, owner = "Independent", rate = 100 }, -- /place/exotic-animals-front | elevation reference 7m away
        { label = "Palmer Fishing Warehouse", compound = 0xDFBBA237, x = -5349.1, y = -3135.2, z = 5.5, owner = "Polilla", rate = 80 }, -- /place/palmer-fishing-warehouse | elevation reference 16m away
        { label = "Nova Auto Junkyard", compound = 0x8E304CE4, x = -2473.7, y = -3406.7, z = 9.3, owner = "M7", rate = 115 }, -- /place/nova-auto-junkyard | elevation reference 11m away
        { label = "Weed Grow", compound = 0x2C2805FA, x = -1356, y = 7112.8, z = 32.3, owner = "M7", rate = 95 }, -- /place/weed-grow | elevation reference 96m away
        { label = "Watson Bay Safehouse", compound = 0x70E97B95, x = -4569.8, y = -2935.7, z = 0, owner = "Polilla", rate = 75 }, -- /place/watson-bay-safehouse | elevation reference 12m away
        { label = "Industrial Weed Grow", compound = 0x4B3CABC3, x = -5334, y = -1167.1, z = 41.5, owner = "Independent", rate = 110 }, -- /place/industrial-weed-grow | elevation reference 355m away
        { label = "Gas Station Meth Front", compound = 0x7C52E132, x = -3375, y = 2821.6, z = 12.8, owner = "Independent", rate = 90 }, -- /place/gas-station-meth-front | elevation reference 7m away
        { label = "Carter Mining Boathouse", compound = 0xD8E66F3B, x = -3886.3, y = 8594.9, z = 6.2, owner = "Independent", rate = 125 }, -- /place/carter-mining-boathouse | elevation reference 12m away
        { label = "Walker Farm", compound = 0xE1BE0096, x = -4709.6, y = 4151.1, z = 43.8, owner = "Independent", rate = 105 }, -- /place/walker-farm | elevation reference 31m away
    },
}

-- Preserve the original numbered slots used for story leads, old saves and
-- guard fallbacks. Compound models are only used on managed posts.
Catalog.women={
        S4S={"0x339426C6C267F239"}, -- g_f_m_san4san_00
        Guardia={"0xD507B1E6ED90A635"}, -- g_f_m_guardia_00
        Kolt={"0x31409CE62C250BDE"}, -- g_f_m_koltandassoc_00
        M7={"0xE0C62E31266A361A"}, -- g_f_m_m7mara_00
        FinalChapter={"0x1FBF3726A9B86031"}, -- g_f_m_finalchapter_00
        Kingfishers={"0xE04258F0C2377648"}, -- g_f_m_kingfishers_00
        Polilla={"0x9739BBF778300C33"}, -- g_f_m_polillanegra_00
        PTT={"0xBD770653856867A6","0x2565FF1B35C166F7"}, -- cashcity and fap
        Independent={
            "0x177DF0988D6088B1", -- cmp_bowl_f_00  -- vise-validate: model-hash
            "0xE3DA5522A9365C52", -- cmp_seed_f_00  -- vise-validate: model-hash
            "0x7DEDF9D2224F94BC", -- ie_flrob_f_00  -- vise-validate: model-hash
        },
        Crew={
            "0x3BB7CAE8B80323BC", -- a_f_x_aa_criminalcity_mixed_mixed_mid_00  -- vise-validate: model-hash
            "0xDA38B803052ADE88", -- a_f_y_aa_streetwear_casual_mixed_mid_00  -- vise-validate: model-hash
            "0x09BA59DF13C72376", -- a_f_y_aa_hiphop_casual_mixed_mid_00  -- vise-validate: model-hash
        },
}
local women={}
for owner,pool in pairs(Catalog.women) do
    local g=Catalog.groups[owner]
    for _,id in ipairs(pool) do
        women[id:upper()]=id
        table.insert(g.models,id)
        if owner~=Catalog.player and owner~="Independent" then Catalog.members[id]=owner end
    end
end
function Catalog.womanModel(model)
    if type(model)=="string" then return women[model:upper()] end
    return nil
end
function Catalog.isWoman(p)
    return p.female==true or Catalog.womanModel(p.look or p.guardModel)~=nil
end
-- Stable visual rolls for posts and individual arrivals. Never draw from
-- the campaign RNG, including when the director has to retry a request.
function Catalog.pickWoman(owner,seed)
    local pool=Catalog.women[owner]
    if not pool then return end
    local n=bit32.bxor(math.floor(seed),0x72AB31)*48271%2147483647
    n=bit32.bxor(n,bit32.rshift(n,13))*48271%2147483647
    if n%3==0 then return pool[1+math.floor(n/3)%#pool] end
    return nil
end
return Catalog
