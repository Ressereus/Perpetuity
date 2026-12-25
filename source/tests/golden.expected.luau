-- Reference values recorded from the 0.5.16 integration before the Chantier 0
-- extraction. Regenerate only for a deliberate simulation change, never to
-- make a failing refactor pass.
return {
    format = 1,
    seed = 63993,
    days = 30,
    stepSeconds = 60,
    state = { bytes = 20922, digest = "02420b3d2d18d86f" },
    checkpoint = { bytes = 18478, digest = "01d039611abfedc2" },
    saved = { bytes = 18852, digest = "2111c3b706961c52" },
    totals = {
        owned = 4, receipts = 63936000, rents = 78000, upkeep = 59040,
        earned = 56064276, fees = 7870945, laundered = 63935221,
        banked = 55148820, rentEarned = 78000, pending = 55148820,
        clean = 934416, cash = 779, arrears = 0, storyBankSpent = 3777000,
    },
}
