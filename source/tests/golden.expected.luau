-- Reference values recorded from the 0.5.16 integration before the Chantier 0
-- extraction. Regenerate only for a deliberate simulation change, never to
-- make a failing refactor pass.
return {
    format = 1,
    seed = 63993,
    days = 30,
    stepSeconds = 60,
    state = { bytes = 20916, digest = "2efbdf1c35b26a2f" },
    checkpoint = { bytes = 18472, digest = "35df73e60e1898a7" },
    saved = { bytes = 18846, digest = "1703e2002662040f" },
    totals = {
        owned = 4, receipts = 6393600, rents = 78000, upkeep = 56850, profit = 2954880,
        earned = 8562172, fees = 786230, laundered = 6393522,
        banked = 8440618, rentEarned = 78000, pending = 8440618,
        clean = 142704, cash = 78, arrears = 0, storyBankSpent = 3758000,
    },
}
