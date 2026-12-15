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
-- Una LoadCharacterAsync que no vuelve en todo este tiempo se da por
-- irrecuperable en esta sesión: se avisa y se expulsa con un mensaje para que
-- vuelva a entrar (sesión nueva). Nunca se lanza otra carga encima: Roblox no
-- permite cancelar la que está colgada.
ReaparicionConfig.CargaIrrecuperable = 90
-- Si a la vez hay más cargas colgadas que esto en todo el servidor, la que
-- falla es la plataforma (servicio de avatares de Roblox): no se expulsa a
-- nadie, se registra y se sigue esperando sin superponer cargas.
ReaparicionConfig.MaxColgadasParaExpulsar = 3
-- Mientras dura un incidente de plataforma, cada cuánto se deja un
-- diagnóstico de que sigue (el inicio y el fin se registran una sola vez).
ReaparicionConfig.DiagnosticoIncidente = 30
-- Un incidente no se cierra apenas las colgadas bajan a 3 o menos: tienen que
-- quedarse así estos segundos seguidos (si vuelven a ser más, sigue el mismo
-- episodio). Mientras tanto, sus cargas siguen protegidas de la expulsión.
ReaparicionConfig.EstabilidadIncidente = 20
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
-- Lugar de regreso (ReglasPosicion): materiales del terreno sobre los que
-- nadie vuelve, suelo que se mueve, y dónde buscar un lugar alternativo
-- cerca de la caída antes de usar el punto de reaparición legítimo.
ReaparicionConfig.MaterialesMortales = { "CrackedLava", "Water" }
ReaparicionConfig.VelocidadSueloMax = 0.5
-- Un lugar alternativo tiene que estar en el mismo piso que la caída (como
-- mucho esta diferencia de altura del suelo) y a la vista desde ella.
ReaparicionConfig.DesnivelMax = 4
ReaparicionConfig.RadiosAlternativos = { 4, 8, 12 }
ReaparicionConfig.DireccionesAlternativas = 8

return ReaparicionConfig
