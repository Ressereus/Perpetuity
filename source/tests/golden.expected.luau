-- Reference values recorded from the 0.5.16 integration before the Chantier 0
-- extraction. Regenerate only for a deliberate simulation change, never to
-- make a failing refactor pass.
return {
    format = 1,
    seed = 63993,
    days = 30,
    stepSeconds = 60,
    state = { bytes = 20916, digest = "01154ba52a821e93" },
    checkpoint = { bytes = 18472, digest = "2bd9561b30eb5e7b" },
    saved = { bytes = 18846, digest = "0dea459714b895bd" },
    totals = {
        owned = 4, receipts = 6393600, rents = 78000, upkeep = 56850, profit = 2954880,
        earned = 8562172, fees = 786230, laundered = 6393522,
        banked = 8440618, rentEarned = 78000, pending = 8440618,
        clean = 142704, cash = 78, arrears = 0, storyBankSpent = 3758000,
    },
}
