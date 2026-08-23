if SERVER then
    resource.AddFile("materials/vgui/iw4/stance_stand.png")
    resource.AddFile("materials/vgui/iw4/stance_crouch.png")
    resource.AddFile("materials/vgui/iw4/stance_prone.png")
    return
end

local MATS = {
    stand = Material("vgui/iw4/stance_stand.png", "smooth"),
    crouch = Material("vgui/iw4/stance_crouch.png", "smooth"),
    prone = Material("vgui/iw4/stance_prone.png", "smooth"),
}

hook.Add("HUDPaint", "IW4_StanceHUD", function()
    if not GetConVar("iw4_cl_stance_hud"):GetBool() then return end

    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() then return end

    local stance = "stand"
    if (ply.IW4IsProne and ply:IW4IsProne())
        or (IW4Prone and IW4Prone.IsEnteringTransition and IW4Prone.IsEnteringTransition(ply)) then
        stance = "prone"
    elseif ply:Crouching() or ply:KeyDown(IN_DUCK) or ply:GetNW2Bool("IW4DuckToggled", false) then
        stance = "crouch"
    end

    local size = math.floor(ScrH() * 0.09)
    local margin = math.floor(ScrH() * 0.03)
    surface.SetDrawColor(255, 255, 255, 190)
    surface.SetMaterial(MATS[stance])
    surface.DrawTexturedRect(margin, ScrH() - size - margin, size, size)
end)
