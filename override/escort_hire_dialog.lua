-- WP6.28: Hire An Escort is the original's shipyard dialog (DLOG 1004) in its hire mode: the same ship grid,
-- Info and picture, the captain's tour description, "Hiring Price:" and "You Have:", and Select and Cancel.
-- DLOG 1010 ("Select an escort type:") is in the data, but the original never opens it.
EscortHireDialog = {}

-- ships: ShipyardRules. offers come from EscortHireRules.offers, terms from EscortHireRules.terms.
function EscortHireDialog.open(width, height, pilot, stellar, ships, clock)
    return Shipyard.open({
        mode = "hire", rules = ships, pilot = pilot, ship = ships.ships[pilot.shipId], object = stellar,
        width = width, height = height, clock = clock or os.clock,
        offers = EscortHireRules.offers(ships, stellar),
        terms = function(ship) return EscortHireRules.terms(ship, stellar) end,
    })
end

-- hire(ship) returns the escort id, or nil and a problem. Returns true when the dialog closes: Cancel, Escape,
-- or a hire.
function EscortHireDialog.update(view, enter, escape, hire)
    if escape then
        if view.info then Shipyard.closeInfo(view) Shipyard.refresh(view) return end
        return true
    end
    if enter and not view.info and view.selected then view.request("buy") end
    view.onHire = hire
    return Shipyard.update(view, function() end) == true
end
