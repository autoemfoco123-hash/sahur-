-- Every line of text in the game, in Portuguese and English.
-- Strings.get(key, ...) picks the language from the player's Roblox locale.
local LocalizationService = game:GetService("LocalizationService")
local RunService = game:GetService("RunService")

local T = {
	pt = {
		title = "SKIN",
		tagline = "ELE ESTÁ USANDO A SUA SKIN.",
		credits = "SKIN\n\nUM JOGO DE epikdata E yink64",
		waiting = "ESPERANDO JOGADORES...",
		starting = "A FITA COMEÇA EM %d",
		night = "NOITE %d",
		night_sub = "22:00 — FIQUEM JUNTOS. CONTEM UNS AOS OUTROS.",
		tape = "REPRODUZIR ▶",
		pause = "PAUSA ▮▮",
		rec = "REC ●",

		-- the TV
		tv_station = "CANAL 4 — AVISO DE EMERGÊNCIA",
		tv_count = "ESTA NOITE HÁ %d DE VOCÊS NA CASA.",
		tv_count_now = "AGORA HÁ %d DE VOCÊS NA CASA.",
		tv_rule = "SE A CONTAGEM DER UM A MAIS, NÃO OLHE PARA A BOCA DELE.",
		tv_rule2 = "NÃO ABRA A PORTA PARA QUEM VOCÊ JÁ ESTÁ VENDO.",
		tv_rule3 = "NUNCA FIQUE SOZINHO COM NINGUÉM.",
		tv_rule4 = "SE VOCÊ ESTIVER LÁ FORA, NÃO OLHE PARA OS POSTES.",
		tv_rule5 = "ELE JÁ ESTÁ DENTRO. ELE SEMPRE ESTEVE.",
		tv_tell = "COMO RECONHECER ESTA NOITE:",
		tell_shadow = "ELES NÃO TÊM SOMBRA.",
		tell_silent = "ELES NÃO FAZEM BARULHO AO ANDAR.",
		tell_stare = "ELES NÃO PARAM DE OLHAR PARA VOCÊ.",
		tell_name = "ELES NÃO SABEM ESCREVER O PRÓPRIO NOME.",
		tell_tall = "ELES SÃO UM POUCO MAIS ALTOS DO QUE DEVERIAM.",
		tell_flicker = "AS LUZES TREMEM PERTO DELES.",
		tv_less = "UM A MENOS.",
		tv_dawn = "06:00. A CONTAGEM ESTÁ CORRETA. BOM DIA.",
		tv_nosignal = "SEM SINAL",
		tv_end = "A CONTAGEM ESTÁ CORRETA: %d.",
		tv_end_twist = "...%d.",
		tv_fail = "A CASA ESTÁ CHEIA.",

		-- prompts
		p_open = "Abrir a porta",
		p_knock = "Bater",
		p_grab = "Agarrar",
		p_throw = "Jogar pra fora",
		p_breaker = "Religar a energia",
		p_antenna = "Arrumar a antena",
		p_door = "Porta",
		p_person = "",
		p_breaker_obj = "Quadro de luz",
		p_antenna_obj = "Antena",

		-- HUD
		h_flashlight = "LANTERNA",
		h_struggle = "SE DEBATA!",
		h_struggle_hint = "Aperte ESPAÇO / toque rápido para se soltar",
		h_carrying = "Leve até a porta da frente para jogar pra fora",
		h_outside = "VOCÊ ESTÁ LÁ FORA. BATA NA PORTA. NÃO OLHE PARA OS POSTES.",
		h_taken = "VOCÊ FOI LEVADO.",
		h_spectating = "ASSISTINDO: %s",
		h_next_night = "Você volta na próxima noite.",
		h_power_out = "A ENERGIA CAIU. O QUADRO DE LUZ FICA NA GARAGEM.",
		h_power_on = "A energia voltou.",
		h_antenna = "A TV PERDEU O SINAL. A ANTENA FICA NO JARDIM.",
		h_antenna_ok = "O sinal voltou.",
		h_knock = "Alguém está batendo na porta.",
		h_window = "Um vidro quebrou em algum lugar da casa.",
		h_broke_free = "Ele se soltou!",
		h_you_broke_free = "Você se soltou.",
		h_thrown_copy = "Não era uma pessoa.",
		h_thrown_human = "Era uma pessoa de verdade.",
		h_someone_taken = "Alguém foi levado.",
		h_failed = "NINGUÉM SOBROU.",
		h_won = "VOCÊS SOBREVIVERAM ÀS 5 NOITES.",
		h_dawn = "06:00",
		h_flash_hint = "[F] LANTERNA",
		h_spectate_hint = "◀ Z     X ▶",
		h_next_in = "PRÓXIMA NOITE EM %d",
		osd_date = "OUT. 14 1996",
		tv_idle = "FIQUEM DENTRO DE CASA. CONTEM UNS AOS OUTROS. NÃO ABRAM A PORTA PARA QUEM VOCÊS JÁ ESTÃO VENDO.",
		tv_lobby = "A TRANSMISSÃO COMEÇA ÀS 22:00",
		h_debug = "[STUDIO] N=fim da noite C=cópia na porta V=cópia dentro J=susto P=energia Q=antena O=sair G=gigante R=reveal",
	},
	en = {
		title = "SKIN",
		tagline = "HE IS WEARING YOUR SKIN.",
		credits = "SKIN\n\nA GAME BY epikdata AND yink64",
		waiting = "WAITING FOR PLAYERS...",
		starting = "THE TAPE STARTS IN %d",
		night = "NIGHT %d",
		night_sub = "22:00 — STAY TOGETHER. COUNT EACH OTHER.",
		tape = "PLAY ▶",
		pause = "PAUSE ▮▮",
		rec = "REC ●",

		tv_station = "CHANNEL 4 — EMERGENCY NOTICE",
		tv_count = "TONIGHT THERE ARE %d OF YOU IN THE HOUSE.",
		tv_count_now = "THERE ARE NOW %d OF YOU IN THE HOUSE.",
		tv_rule = "IF THE COUNT IS ONE MORE, DO NOT LOOK AT ITS MOUTH.",
		tv_rule2 = "DO NOT OPEN THE DOOR FOR SOMEONE YOU CAN ALREADY SEE.",
		tv_rule3 = "NEVER STAY ALONE WITH ANYONE.",
		tv_rule4 = "IF YOU ARE OUTSIDE, DO NOT LOOK AT THE STREET LAMPS.",
		tv_rule5 = "IT IS ALREADY INSIDE. IT ALWAYS WAS.",
		tv_tell = "HOW TO TELL TONIGHT:",
		tell_shadow = "THEY CAST NO SHADOW.",
		tell_silent = "THEY MAKE NO SOUND WHEN THEY WALK.",
		tell_stare = "THEY NEVER STOP LOOKING AT YOU.",
		tell_name = "THEY CANNOT SPELL THEIR OWN NAME.",
		tell_tall = "THEY ARE A LITTLE TALLER THAN THEY SHOULD BE.",
		tell_flicker = "THE LIGHTS FLICKER NEAR THEM.",
		tv_less = "ONE LESS.",
		tv_dawn = "06:00. THE COUNT IS CORRECT. GOOD MORNING.",
		tv_nosignal = "NO SIGNAL",
		tv_end = "THE COUNT IS CORRECT: %d.",
		tv_end_twist = "...%d.",
		tv_fail = "THE HOUSE IS FULL.",

		p_open = "Open the door",
		p_knock = "Knock",
		p_grab = "Grab",
		p_throw = "Throw out",
		p_breaker = "Turn the power back on",
		p_antenna = "Fix the antenna",
		p_door = "Door",
		p_person = "",
		p_breaker_obj = "Breaker box",
		p_antenna_obj = "Antenna",

		h_flashlight = "FLASHLIGHT",
		h_struggle = "STRUGGLE!",
		h_struggle_hint = "Mash SPACE / tap fast to break free",
		h_carrying = "Take it to the front door to throw it out",
		h_outside = "YOU ARE OUTSIDE. KNOCK ON THE DOOR. DO NOT LOOK AT THE LAMPS.",
		h_taken = "YOU WERE TAKEN.",
		h_spectating = "WATCHING: %s",
		h_next_night = "You come back next night.",
		h_power_out = "THE POWER IS OUT. THE BREAKER BOX IS IN THE GARAGE.",
		h_power_on = "The power is back.",
		h_antenna = "THE TV LOST ITS SIGNAL. THE ANTENNA IS IN THE FRONT YARD.",
		h_antenna_ok = "The signal is back.",
		h_knock = "Someone is knocking on the door.",
		h_window = "Glass broke somewhere in the house.",
		h_broke_free = "It broke free!",
		h_you_broke_free = "You broke free.",
		h_thrown_copy = "It was not a person.",
		h_thrown_human = "That was a real person.",
		h_someone_taken = "Someone was taken.",
		h_failed = "NO ONE IS LEFT.",
		h_won = "YOU SURVIVED ALL 5 NIGHTS.",
		h_dawn = "06:00",
		h_flash_hint = "[F] FLASHLIGHT",
		h_spectate_hint = "◀ Z     X ▶",
		h_next_in = "NEXT NIGHT IN %d",
		osd_date = "OCT. 14 1996",
		tv_idle = "STAY INSIDE. COUNT EACH OTHER. DO NOT OPEN THE DOOR FOR SOMEONE YOU CAN ALREADY SEE.",
		tv_lobby = "BROADCAST BEGINS AT 22:00",
		h_debug = "[STUDIO] N=end night C=copy at door V=copy inside J=jumpscare P=power Q=antenna O=go outside G=giant R=reveal",
	},
}

local Strings = {}

local lang: string? = nil

function Strings.lang(): string
	if lang then
		return lang
	end
	local id = "en"
	if RunService:IsClient() then
		local ok, loc = pcall(function()
			return LocalizationService.RobloxLocaleId
		end)
		if ok and type(loc) == "string" and string.sub(string.lower(loc), 1, 2) == "pt" then
			id = "pt"
		end
	end
	lang = id
	return id
end

function Strings.get(key: string, ...: any): string
	local t = T[Strings.lang()] or T.en
	local s = t[key] or T.en[key] or key
	if select("#", ...) > 0 then
		local ok, out = pcall(string.format, s, ...)
		if ok then
			return out
		end
	end
	return s
end

return Strings
