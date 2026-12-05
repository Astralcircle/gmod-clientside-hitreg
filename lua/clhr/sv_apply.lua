local CLHR = CLHR

local clhr_nofirebulletsincallback = GetConVar("clhr_nofirebulletsincallback")

local pending
hook.Add("EntityTakeDamage", "CLHR_AccumulateDamage", function(vic, dmginfo)
	local info = pending
	if not info then return end

	pending = nil

	if vic ~= info.vic
		or dmginfo:GetAttacker() ~= info.ply
		or dmginfo:GetInflictor() ~= info.infl
		or CurTime() ~= info.applycrt
	then
		return
	end

	local multi = info.multi
	if not multi then
		multi = {}
		info.multi = multi
	end

	local acc = multi[vic]

	if info.add then
		info.add = nil

		if not acc then
			acc = {dmg = 0}
			multi[vic] = acc
		end

		acc.dmg = acc.dmg + dmginfo:GetDamage()

		local frc = dmginfo:GetDamageForce()
		if acc.frc then
			acc.frc:Add(frc)
		else
			acc.frc = frc
		end

		return true
	end

	if acc then
		multi[vic] = nil

		dmginfo:AddDamage(acc.dmg)

		if acc.frc then
			acc.frc:Add(dmginfo:GetDamageForce())
			dmginfo:SetDamageForce(acc.frc)
		end
	end
end)

local function applyhit(ply, h)
	local dmginfo = DamageInfo()

	for setter, val in pairs(h.dmginfo) do
		if val ~= nil and (not isentity(val) or IsValid(val)) then
			dmginfo[setter](dmginfo, val)
		end
	end

	local trace = h.newtrace
	local info = h.info

	trace.CLHR_CommandNumber = info.cmd
	trace.CLHR_StoredData = h.origtrace and h.origtrace.CLHR_StoredData

	if info.cb then
		-- another addon's callback erroring must not leave SuppressHostEvents/LagCompensation in a bad state
		xpcall(info.cb, ErrorNoHaltWithStack, ply, trace, dmginfo)
	end

	local vic = trace.Entity
	if not IsValid(vic) then
		return
	end

	local phys = vic:GetPhysicsObject()
	if IsValid(phys) and (vic:GetMoveType() == MOVETYPE_VPHYSICS or vic:IsNPC()) then
		local dir = trace.Normal
		if dir:LengthSqr() < 1e-6 then
			dir = (trace.HitPos - trace.StartPos):GetNormalized()
		end
		dmginfo:SetDamageForce(dir * (info.force or 1) * phys:GetMass())
	end

	info.ply = ply
	info.infl = dmginfo:GetInflictor()
	info.applycrt = CurTime()
	info.vic = vic
	info.add = h ~= info.lasthit[vic]

	pending = info
	vic:DispatchTraceAttack(dmginfo, trace)
	pending = nil
end

local function dohits(ply, hit, lc)
	if not hit then
		if lc then
			ply:LagCompensation(false)
		end
		return
	end

	if clhr_nofirebulletsincallback:GetBool() then
		CLHR.IgnoreBulletPlayer = ply
		CLHR.IgnoreBulletTime = CurTime()
	end

	SuppressHostEvents(ply)

	while hit do
		local h = hit
		hit = h.nxt

		if not xpcall(applyhit, ErrorNoHaltWithStack, ply, h) then
			pending = nil
		end
	end

	CLHR.IgnoreBulletPlayer = nil
	CLHR.IgnoreBulletTime = nil

	SuppressHostEvents(NULL)

	if lc then
		ply:LagCompensation(false)
	end
end

function CLHR.OnSetupMove(ply, mv)
	if mv:KeyPressed(IN_DUCK) and not ply:OnGround() then
		local crt = CurTime()
		ply.CLHR_airDuck = math.Clamp(
			crt + 0.5, (ply.CLHR_airDuck or 0) + 0.5, crt + 2
		)
	end

	local wanthit = ply.CLHR_wantHit
	ply.CLHR_wantHit = nil

	local hit, lagcomp

	while wanthit do
		local whit = wanthit
		wanthit = whit.nxt

		local tick = engine.TickCount()

		if whit.tick ~= tick - 1 and whit.tick ~= tick then
			continue
		end

		do
			local ok, lc, h = xpcall(CLHR.Validate, ErrorNoHaltWithStack, ply, whit, lagcomp)

			if ok then
				lagcomp = lc or false

				if h then
					h.nxt = hit
					hit = h
				end
			else
				ply:LagCompensation(false)
				lagcomp = false
			end
		end
	end

	if hit or lagcomp then
		return dohits(ply, hit, lagcomp)
	end
end
