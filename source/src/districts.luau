-- Leonida hunt areas in stable save order. Append new rows at the end.
-- VISE plugins/vise-menu/src/world_poi_catalog.hpp, GTA VI 1.0.2.1 en-US.
-- Names and XYZ come directly from kWorldPoiCatalog (2,757 entries).
-- The VISE catalog credits shyncf-source/gta6-runtime-hashes for POI data.
-- Each comment gives the one-based POI row and a second named row within
-- 105 m horizontally and 1.5 m vertically. Some labels share one location.
-- The radius is the search area in meters. Find an exterior pedestrian
-- position on loaded ground before spawning anyone around the landmark.
local places={
    -- POI 844, elevation reference 1452
    {label="247 Gas - West Kalaga",x=-4049.1,y=7184.3,z=65.6,radius=115},
    -- POI 991, elevation reference 2360
    {label="Redshaw's Gasoline",x=-3155.3,y=6972.4,z=139.8,radius=95},
    -- POI 523, elevation reference 1404
    {label="Lennie's Diner",x=-5173.8,y=6900.4,z=39,radius=105},
    -- POI 983, elevation reference 438
    {label="Globe Oil Gas - Grayson",x=-5765.9,y=6619.7,z=16.1,radius=90},
    -- POI 179, elevation reference 2599
    {label="Trotman's Supermarket",x=-1124.6,y=6470.7,z=31.7,radius=100},
    -- POI 39, elevation reference 2239
    {label="One-Eyed Willie's Auto Shop",x=-1850.2,y=5649.4,z=28.7,radius=105},
    -- POI 590, elevation reference 886
    {label="Paradise Wines Vineyard Bar",x=-3351.4,y=5342,z=45,radius=120},
    -- POI 177, elevation reference 1348
    {label="Thrillbilly Mud Club Drinks Tent",x=-3776.5,y=4914.1,z=19,radius=120},
    -- POI 1501, elevation reference 316
    {label="Ambrosia Raceway Park",x=-2978.9,y=4638.7,z=25.7,radius=120},
    -- POI 744, elevation reference 504
    {label="Wine Stand",x=-5744.9,y=4245.6,z=25.9,radius=95},
    -- POI 855, elevation reference 840
    {label="Arrow Gas - Waning Sands",x=-321.3,y=4232.3,z=6,radius=105},
    -- POI 1499, elevation reference 1500
    {label="Ambrosia Farms",x=-3757,y=4214.1,z=48.8,radius=130},
    -- POI 790, elevation reference 1134
    {label="Frontier Mini Golf",x=-278.3,y=3736.3,z=8.6,radius=100},
    -- POI 18, elevation reference 1378
    {label="Port Gellhorn Motel",x=-5362.8,y=3483.1,z=67.3,radius=90},
    -- POI 849, elevation reference 1491
    {label="Arrow Gas - Belville",x=-781.3,y=2837.6,z=8.3,radius=100},
    -- POI 1691, elevation reference 926
    {label="Cellerica Center",x=-1294.6,y=2700,z=11.2,radius=105},
    -- POI 2345, elevation reference 1166
    {label="Raceway Garage",x=-6786.2,y=2331.2,z=18.8,radius=110},
    -- POI 55, elevation reference 1951
    {label="Pay 'n' Spray - Washington Beach",x=1488.3,y=2146.1,z=5.5,radius=90},
    -- POI 752, elevation reference 751
    {label="Y Hotel Outdoor Bar",x=2061.3,y=1608.3,z=4.7,radius=90},
    -- POI 2502, elevation reference 682
    {label="Swampy Sal's Safari",x=-3303.3,y=1402.7,z=4.7,radius=125},
    -- POI 542, elevation reference 2156
    {label="Mamma Cita's Cafe - Ocean Beach",x=1682.6,y=1343.9,z=3.1,radius=95},
    -- POI 636, elevation reference 993
    {label="RON Car Wash - Balsero",x=-2032.1,y=1146.6,z=6.4,radius=95},
    -- POI 197, elevation reference 1013
    {label="Xero Food Mart - South Kelly County",x=-5332.2,y=1097.7,z=57.5,radius=85},
    -- POI 437, elevation reference 377
    {label="Elena's Fruit Market",x=-2883.3,y=758.7,z=3.7,radius=105},
    -- POI 2041, elevation reference 1869
    {label="King Gator Adventure Golf",x=-3880.6,y=705.8,z=5.1,radius=125},
    -- POI 1849, elevation reference 457
    {label="Galina Opera House",x=-491.7,y=700.7,z=4.2,radius=95},
    -- POI 1964, elevation reference 965
    {label="Harrison Harbor",x=1322.3,y=301,z=3.9,radius=85},
    -- POI 394, elevation reference 270
    {label="Coffee Bandstand",x=-6975.5,y=276.4,z=13.6,radius=85},
    -- POI 549, elevation reference 2533
    {label="Marbles - West Vice-Dale County",x=-4411.6,y=241.3,z=11.2,radius=125},
    -- POI 638, elevation reference 1680
    {label="RON Car Wash - Salton",x=-1984.7,y=198.3,z=3.3,radius=95},
    -- POI 508, elevation reference 795
    {label="Knick Knack Paddle Shack",x=-268.7,y=-49.3,z=3,radius=95},
    -- POI 632, elevation reference 633
    {label="Romeo Cole Beachside Bar",x=2015,y=-54.4,z=2.8,radius=90},
    -- POI 2729, elevation reference 1373
    {label="Wyman's Auto Salvage",x=-5982.3,y=-177.1,z=3.6,radius=115},
    -- POI 2409, elevation reference 421
    {label="Shady Grove Mall",x=-791.7,y=-253.3,z=3,radius=100},
    -- POI 1972, elevation reference 679
    {label="Hickston Haul",x=-4273.3,y=-353,z=12.3,radius=120},
    -- POI 2723, elevation reference 245
    {label="Willie's Service Center",x=-1425.1,y=-550.4,z=3.4,radius=95},
    -- POI 2498, elevation reference 543
    {label="Sunrise Motel",x=-947.4,y=-930.3,z=3.2,radius=95},
    -- POI 2456, elevation reference 936
    {label="South Shore Tower",x=-654,y=-1290.4,z=2.8,radius=95},
    -- POI 354, elevation reference 1443
    {label="Brodies Snack Bar - Catalan Key",x=43.5,y=-1659,z=7.1,radius=95},
    -- POI 1509, elevation reference 1199
    {label="Aqua Stadium",x=597.2,y=-1856.6,z=2.3,radius=120},
    -- POI 2647, elevation reference 929
    {label="Vice City Hall",x=-971.5,y=-2165.6,z=3.7,radius=110},
    -- POI 2306, elevation reference 884
    {label="Pelican Valley Center",x=-3815.3,y=-2650.4,z=14,radius=95},
    -- POI 524, elevation reference 1008
    {label="Leonida Truck Stop",x=-3271.6,y=-2961.4,z=8.8,radius=110},
    -- POI 2254, elevation reference 589
    {label="Paradise RV Park",x=-4043.7,y=-3123.8,z=7.5,radius=95},
    -- POI 990, elevation reference 90
    {label="Randy's Big Gas Mart",x=-4849.5,y=-3373.8,z=4.1,radius=90},
    -- POI 466, elevation reference 1915
    {label="Grassrivers Cafe & Deli",x=-2667.2,y=-4724.9,z=3,radius=90},
    -- POI 692, elevation reference 170
    {label="The Rusty Anchor Outdoor Bar",x=-2258.6,y=-5264.9,z=4.3,radius=90},
    -- POI 498, elevation reference 2137
    {label="Jeb's Snack Bar",x=-2028,y=-5644.8,z=3.7,radius=95},
    -- POI 705, elevation reference 1331
    {label="The Wonder Whale Picnic Area",x=-2907.2,y=-6384.2,z=3.8,radius=90},
    -- POI 1016, elevation reference 2734
    {label="Xero Gas - Southwind",x=-6393.8,y=-6403.9,z=3.2,radius=85},
}
-- Keep the original venue sizes together. Both the map and the footpath
-- sampler use the expanded radius, including when reloading an older job.
for _,venue in ipairs(places) do venue.radius*=1.5 end
return places
