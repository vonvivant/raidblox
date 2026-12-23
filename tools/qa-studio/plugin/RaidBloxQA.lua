-- Plugin de QA de RaidBlox (temporal: tools/qa-studio/ejecutar.ps1 lo instala
-- y lo quita). Solo actúa en un place que tenga ServerStorage.RaidBloxQA_Auto,
-- que existe únicamente en el place armado con tools/qa-studio/qa.project.json.
-- Lanza una prueba en modo Play con StudioTestService y escribe el resultado
-- en la salida (y por lo tanto en el log de Studio).
local RunService = game:GetService("RunService")
if RunService:IsRunning() then
	return
end
if not game:GetService("ServerStorage"):FindFirstChild("RaidBloxQA_Auto") then
	return
end
local HttpService = game:GetService("HttpService")
task.wait(8)
print("[QA] plugin: ejecutando la suite del Paladín en modo Play")
local ok, res = pcall(function()
	return game:GetService("StudioTestService"):ExecutePlayModeAsync({ Suite = "Paladin" })
end)
print("[QA] RESULTADO " .. tostring(ok) .. " " .. (if ok then HttpService:JSONEncode(res) else tostring(res)))
print("[QA] FIN")
