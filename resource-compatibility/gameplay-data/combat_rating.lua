-- Override Bible, Appendix I, and STR# 138 in Override Data 1.
CombatRating = {
    thresholds = { 0, 1, 100, 200, 400, 800, 1600, 3200, 6400, 12800, 25600 },
    names = { "Harmless", "Mostly Harmless", "Fair", "Average", "Above Average", "Competent",
              "Noteworthy", "Excellent", "Dangerous", "Deadly", "Ultimate" },
}

-- Returns the zero-based band and its name. Mission thresholds use the unbanded score.
function CombatRating.fromKills(kills)
    for index = #CombatRating.thresholds, 1, -1 do
        if kills >= CombatRating.thresholds[index] then return index - 1, CombatRating.names[index] end
    end
end
