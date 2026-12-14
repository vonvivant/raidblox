--!strict
-- ReaparicionConfig: todos los tiempos de muerte, resurrección y reaparición
-- (docs/combate.md, «Muerte, resurrección y reaparición»). Segundos, en hora
-- del servidor (Workspace:GetServerTimeNow()).

local ReaparicionConfig = {}

-- Ventana normal para recibir una resurrección; al vencer, reaparece solo.
ReaparicionConfig.Ventana = 120
-- Lo más que puede sumar la Guardia de los Caídos (PALADIN_023).
ReaparicionConfig.ExtraMax = 30
-- «Reaparecer ahora» se habilita a los 5 s de morir.
ReaparicionConfig.VoluntariaTras = 5
-- Si al vencer hay una reserva de resurrección vigente se espera a que se
-- resuelva, pero como mucho esto más (después se reaparece igual).
ReaparicionConfig.EsperaReservaMax = 10
-- Una carga de personaje (LoadCharacterAsync + registro del combatiente) que
-- tarde más que esto pierde el turno: otra operación puede tomarlo y la vieja
-- queda obsoleta (su resultado se descarta).
ReaparicionConfig.TimeoutCarga = 25
-- Espera del combatiente nuevo después de cargar el personaje.
ReaparicionConfig.TimeoutRegistro = 8
-- Tras una carga fallida, en cuánto se reintenta (nunca queda muerto ni sin
-- personaje para siempre).
ReaparicionConfig.Recuperacion = 3
-- Cada cuánto el servidor revisa vencimientos.
ReaparicionConfig.Pulso = 0.5
-- Modos con su propia rotación de muertes (Arena, Guerra, mazmorra caída):
-- reaparición rápida sin resurrección, como el RespawnTime de Roblox que
-- usaban antes.
ReaparicionConfig.Rapida = 5
-- Reservas de resurrección que admite una misma muerte: quien empieza y corta
-- casteos no puede retener a nadie (ni bloquearle «Reaparecer ahora»).
ReaparicionConfig.MaxReservas = 3
-- La posición de la muerte sale de la última posición validada por el
-- AntiCheat; si la que informa el personaje se aleja más que esto, se usa la
-- validada (el cliente es dueño de la física de su personaje).
ReaparicionConfig.DesvioPosicionMax = 12

return ReaparicionConfig
