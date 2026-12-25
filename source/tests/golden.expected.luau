-- Reference values recorded from the 0.5.16 integration before the Chantier 0
-- extraction. Regenerate only for a deliberate simulation change, never to
-- make a failing refactor pass.
return {
    format = 1,
    seed = 63993,
    days = 30,
    stepSeconds = 60,
    state = { bytes = 20803, digest = "1d9289612af61c19" },
    checkpoint = { bytes = 18439, digest = "16fcec3e1c9158e2" },
    saved = { bytes = 18813, digest = "215cccc6044c6541" },
    totals = {
        owned = 4, receipts = 63936000, rents = 78000, upkeep = 59040,
        earned = 56064276, fees = 7870945, laundered = 63935221,
        banked = 55148820, rentEarned = 78000, pending = 55148820,
        clean = 934416, cash = 779, arrears = 0, storyBankSpent = 3777000,
    },
}
