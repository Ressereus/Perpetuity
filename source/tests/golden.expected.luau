-- Reference values recorded from the 0.5.16 integration before the Chantier 0
-- extraction. Regenerate only for a deliberate simulation change, never to
-- make a failing refactor pass.
return {
    format = 1,
    seed = 63993,
    days = 30,
    stepSeconds = 60,
    state = { bytes = 20915, digest = "2a7565c80ba2ef3c" },
    checkpoint = { bytes = 18471, digest = "112311083a27c81e" },
    saved = { bytes = 18845, digest = "2a19d29b2d2947bf" },
    totals = {
        owned = 4, receipts = 6393600, rents = 78000, upkeep = 56850,
        earned = 5607292, fees = 786230, laundered = 6393522,
        banked = 5534986, rentEarned = 78000, pending = 5534986,
        clean = 93456, cash = 78, arrears = 0, storyBankSpent = 3758000,
    },
}
