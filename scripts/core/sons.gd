extends Node
## Sons et musique.
##
## Pour rester fluide sur Quest :
## - Les sons sont chargés en fond (threads) au démarrage, pas au moment de jouer.
## - Une réserve fixe de 16 "voix" 3D : jamais de création pendant le combat.
##   Si toutes sont occupées, on reprend la plus ancienne.
## - Les grognements sont espacés (pas plus d'un toutes les 0,6 s) : moins de
##   mixage pour le processeur, et plus flippant qu'un brouhaha.
## - La musique est un .ogg lu en flux (décodé petit à petit).
## - Une seule réverbération, sur le bus des effets, pour tout le couloir.

const VOICES := 16
const SOUNDS_DIR := "res://assets/sons/"
const MUSIC_PATH := "res://assets/sons/musique_ambiance.ogg"
const MUSIC_DB := -14.0
const LIBRARY := {
	&"tir": ["tir"],
	&"chair": ["chair_1", "chair_2", "chair_3", "horreur/chair_os_2"],
	&"os": ["horreur/chair_os_1"],
	&"ricochet": ["ricochet"],
	&"grogne": ["grogne_1", "grogne_2", "grogne_3", "grogne_4", "horreur/zombie_1", "horreur/zombie_2", "horreur/zombie_3"],
	&"mort": ["mort"],
	&"coup": ["coup"],
	&"pas": ["pas_1", "pas_2", "pas_3", "pas_4"],
	&"hache": ["hache"],
	&"chien": ["chien_1", "chien_2"],
	# Vrais cris (CC0, OpenGameArt : voir horreur/CREDITS.txt).
	&"cri": ["horreur/cri_humain_1", "horreur/cri_humain_2", "horreur/cri_humain_3", "horreur/cri_humain_4"],
	&"hurlement": ["horreur/hurlement_1", "horreur/hurlement_2", "horreur/hurlement_3", "horreur/hurlement_4"],
}

var neon_stream: AudioStream

var _streams := {}   # nom -> Array d'AudioStream
var _voices: Array[AudioStreamPlayer3D] = []
var _next := 0
var _music: AudioStreamPlayer
var _last_growl_ms := -10000


func _ready() -> void:
	# Les cris du menu pause doivent s'entendre, jeu figé.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	for i in VOICES:
		var v := AudioStreamPlayer3D.new()
		v.bus = &"Effets"
		v.unit_size = 4.0
		v.max_distance = 30.0
		v.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(v)
		_voices.append(v)

	_music = AudioStreamPlayer.new()
	_music.bus = &"Musique"
	add_child(_music)

	for key: StringName in LIBRARY:
		_streams[key] = []
		for file: String in LIBRARY[key]:
			Streamer.load_async(SOUNDS_DIR + file + ".wav", _on_loaded.bind(key))
	Streamer.load_async(SOUNDS_DIR + "neon.wav", _on_neon_loaded)
	Streamer.load_async(MUSIC_PATH, _on_music_loaded)


func _setup_buses() -> void:
	if AudioServer.get_bus_index(&"Effets") == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, &"Effets")
		AudioServer.set_bus_send(i, &"Master")
		var reverb := AudioEffectReverb.new()
		reverb.room_size = 0.65
		reverb.damping = 0.55
		reverb.spread = 0.8
		reverb.dry = 1.0
		reverb.wet = 0.22
		AudioServer.add_bus_effect(i, reverb)
	if AudioServer.get_bus_index(&"Musique") == -1:
		AudioServer.add_bus()
		var j := AudioServer.bus_count - 1
		AudioServer.set_bus_name(j, &"Musique")
		AudioServer.set_bus_send(j, &"Master")


func _on_loaded(res: Resource, key: StringName) -> void:
	if res is AudioStream:
		(_streams[key] as Array).append(res)


func _on_neon_loaded(res: Resource) -> void:
	var wav := res as AudioStreamWAV
	if wav:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	neon_stream = res as AudioStream


func _on_music_loaded(res: Resource) -> void:
	var ogg := res as AudioStreamOggVorbis
	if ogg == null:
		return
	ogg.loop = true
	_music.stream = ogg
	_music.volume_db = -40.0
	_music.play()
	# Montée douce de la musique.
	create_tween().tween_property(_music, "volume_db", MUSIC_DB, 6.0)


## Joue un son à un endroit du monde. pitch_var = variation aléatoire de hauteur
## (évite l'effet "toujours le même son").
func play(key: StringName, pos: Vector3, volume_db: float = 0.0, pitch_var: float = 0.08) -> void:
	var list: Array = _streams.get(key, [])
	if list.is_empty():
		return
	if key == &"grogne":
		var now := Time.get_ticks_msec()
		if now - _last_growl_ms < 600:
			return
		_last_growl_ms = now
	var v := _free_voice()
	v.stop()
	v.stream = list[randi() % list.size()]
	v.global_position = pos
	v.volume_db = volume_db
	v.pitch_scale = randf_range(1.0 - pitch_var, 1.0 + pitch_var)
	v.play()


## Un des sons d'une famille, pour une voix attachée à un objet (la Bête).
func flux(key: StringName) -> AudioStream:
	var list: Array = _streams.get(key, [])
	return null if list.is_empty() else list[randi() % list.size()]


func _free_voice() -> AudioStreamPlayer3D:
	for i in VOICES:
		var v := _voices[(_next + i) % VOICES]
		if not v.playing:
			_next = (_next + i + 1) % VOICES
			return v
	# Toutes occupées : on reprend la plus ancienne.
	var oldest := _voices[_next]
	_next = (_next + 1) % VOICES
	return oldest


## Fabrique le grésillement d'un néon (une boucle attachée à la lampe).
func make_neon_player() -> AudioStreamPlayer3D:
	if neon_stream == null:
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = neon_stream
	p.bus = &"Effets"
	p.volume_db = -10.0
	p.unit_size = 1.5
	p.max_distance = 12.0
	p.autoplay = true
	return p
