if game.SinglePlayer() then
	return
end

CLHR = CLHR or {}
CLHR.Exceptions = CLHR.Exceptions or {}

include("clhr/sh_clhr.lua")
