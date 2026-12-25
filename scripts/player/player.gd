class_name Player
extends CharacterBody3D
## Le joueur. Deux modes :
## - VR (casque branché ou Quest) : main droite = arme, main gauche = lampe.
##   Stick gauche = avancer, stick droit = tourner par crans, gâchette = tirer,
##   B = changer d'arme (pistolet / hache : avec la hache, on frappe pour de vrai).
## - Écran (pas de casque) : pour tester vite sur PC.
##   ZQSD/WASD + souris, clic gauche = tirer / frapper, F = lampe, F12 = capture,
##   1 / 2, A (clavier français) ou molette = changer d'arme.
##   R = recharger, Échap = pause.
## Recharger en VR : approcher la main gauche (la lampe) du pistolet.
## Pause en VR : bouton menu de la manette gauche.

signal died
signal pause_requested

const SPEED := 2.5
const SNAP_DEG := 30.0
const GRAVITY := 9.8
const EYE_HEIGHT := 1.65

var vr := false
var bench := false
var rail := false         # assis dans le wagon du grand huit : on ne marche pas
var frozen := true        # immobile tant que le sol n'est pas construit
var hp := 100
var dead := false
var mortel := true         # false en mode test : on ne meurt pas
var invincible := false    # mode testeur (--testeur) : les coups ne retirent pas de vie
var in_menu := false       # un menu est ouvert : la gâchette ne tire pas
var _hp_f := 100.0
var _since_hurt := 0.0
var _life: Label3D
var _life_shown := -1
var _reload_msg_t := 0.0
var head: Node3D
var gun: Gun
var axe: Hache
var weapon := 0            # 0 = pistolet, 1 = hache
var flashlight: SpotLight3D
var blood: SangVisage      # sang sur le visage

var _origin: XROrigin3D
var _left: XRController3D
var _right: XRController3D
var _snap_ready := true
var _pitch := 0.0
var _hurt: MeshInstance3D
var _hurt_mat: StandardMaterial3D
var _hurt_t := 0.0
var _hud: Label3D
var _hud_t := 0.0
var _bench_fire_t := 0.0
var _step_dist := 0.0
var _fade_mat: StandardMaterial3D
var _fade: MeshInstance3D
var _msg: Label3D
var _msg_t := 0.0
## Mode test : renvoie le point où aller (fourni par le donjon).
var guide := Callable()
## Prendre / utiliser un objet : on_hand.call(action, main, vr) (fourni par le donjon).
var on_hand := Callable()
var _grip := {}            # main -> gâchette de saisie serrée ?
## v32 : mode assis. En VR, la vue est remontée pour que les yeux soient à
## la hauteur d'un adulte debout (mesurée sur la vraie tête du joueur).
const EYES_STANDING := 1.65
var _assis_t := 2.0        # mesure de la tête 2 s après le début (suivi prêt)


func setup(is_vr: bool, is_bench: bool) -> void:
	vr = is_vr
	bench = is_bench
	add_to_group("player")
	collision_layer = 2           # couche 2 : joueur
	collision_mask = 1 | 4        # bloqué par le monde et les ennemis
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.7
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(0, 0.85, 0)
	add_child(cs)

	gun = Gun.new()
	gun.shooter = self
	axe = Hache.new()
	axe.shooter = self
	axe.vr = vr
	flashlight = SpotLight3D.new()
	flashlight.light_color = Color(0.9, 0.95, 1.0)
	flashlight.light_energy = 3.0
	flashlight.spot_range = 18.0
	flashlight.spot_angle = 24.0
	flashlight.spot_attenuation = 0.8
	# Ombres de la lampe torche (les monstres projettent leur ombre sur les
	# murs) : qualité haute et ultra, aussi sur le Quest.
	flashlight.shadow_enabled = Qualite.flashlight_shadow()
	flashlight.shadow_bias = 0.04
	flashlight.shadow_normal_bias = 1.5

	_hud = Label3D.new()
	_hud.font_size = 24
	_hud.pixel_size = 0.0006
	_hud.no_depth_test = true
	_hud.modulate = Color(0.6, 1.0, 0.6)
	_hud.billboard = BaseMaterial3D.BILLBOARD_DISABLED

	if vr:
		_origin = XROrigin3D.new()
		add_child(_origin)
		_origin.position.y = 0.45 if Sauvegarde.assis else 0.0
		var cam := XRCamera3D.new()
		cam.near = 0.05
		cam.far = 60.0
		_origin.add_child(cam)
		head = cam
		_left = XRController3D.new()
		_left.tracker = &"left_hand"
		_left.pose = &"aim"
		_origin.add_child(_left)
		_right = XRController3D.new()
		_right.tracker = &"right_hand"
		_right.pose = &"aim"
		_origin.add_child(_right)
		_right.add_child(gun)
		_right.add_child(axe)
		axe.on_hit = func(strength: float) -> void: _right.trigger_haptic_pulse(&"haptic", 0.0, strength, 0.12, 0.0)
		_left.add_child(flashlight)
		# Petite "montre" de perf sur le poignet gauche.
		_hud.position = Vector3(0, 0.04, 0.1)
		_hud.rotation = Vector3(-1.2, 0, 0)
		_left.add_child(_hud)
		_right.button_pressed.connect(_on_right_button)
		_left.button_pressed.connect(_on_left_button)
		# En pause, les manettes et le casque continuent à suivre les mains
		# et la tête (pour viser le menu) ; l'arme et la lampe, non.
		_origin.process_mode = Node.PROCESS_MODE_ALWAYS
		for n: Node in [gun, axe, flashlight]:
			n.process_mode = Node.PROCESS_MODE_PAUSABLE
	else:
		var cam := Camera3D.new()
		cam.near = 0.05
		cam.far = 60.0
		cam.position = Vector3(0, EYE_HEIGHT, 0)
		add_child(cam)
		cam.current = true
		head = cam
		gun.position = Vector3(0.18, -0.2, -0.35)
		cam.add_child(gun)
		# Penchée sur le côté : on voit le fer, et le coup part en diagonale.
		axe.position = Vector3(0.26, -0.3, -0.32)
		axe.rotation = Vector3(0, 0.25, -1.1)
		cam.add_child(axe)
		flashlight.position = Vector3(-0.15, -0.15, -0.1)
		cam.add_child(flashlight)
		_hud.position = Vector3(-0.17, 0.09, -0.3)
		_hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		cam.add_child(_hud)
		if not bench:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	axe.set_active(false)
	gun.on_empty = _on_gun_empty

	# La vie : sur le dos de la main gauche en VR, en bas à gauche à l'écran.
	_life = Label3D.new()
	_life.font_size = 36
	_life.outline_size = 8
	_life.no_depth_test = true
	_life.render_priority = 13
	_life.outline_render_priority = 12
	if vr:
		_life.pixel_size = 0.0008
		_life.position = Vector3(0, 0.045, 0.06)
		_life.rotation = Vector3(-0.9, 0, 0)
		_left.add_child(_life)
	else:
		_life.pixel_size = 0.00045
		_life.position = Vector3(-0.2, -0.13, -0.3)
		_life.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		head.add_child(_life)
	_update_life()

	# Voile rouge quand on est blessé.
	_hurt_mat = StandardMaterial3D.new()
	_hurt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hurt_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hurt_mat.no_depth_test = true
	_hurt_mat.render_priority = 10
	_hurt_mat.albedo_color = Color(0.6, 0.0, 0.0, 0.0)
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	q.material = _hurt_mat
	_hurt = MeshInstance3D.new()
	_hurt.mesh = q
	_hurt.position = Vector3(0, 0, -0.12)
	_hurt.visible = false
	head.add_child(_hurt)

	blood = SangVisage.new()
	head.add_child(blood)

	# Fondu au noir (changement de niveau).
	_fade_mat = StandardMaterial3D.new()
	_fade_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fade_mat.no_depth_test = true
	_fade_mat.render_priority = 11
	_fade_mat.albedo_color = Color(0, 0, 0, 0)
	var fq := QuadMesh.new()
	fq.size = Vector2(1.0, 1.0)
	fq.material = _fade_mat
	_fade = MeshInstance3D.new()
	_fade.mesh = fq
	_fade.position = Vector3(0, 0, -0.11)
	_fade.visible = false
	head.add_child(_fade)

	# Messages (nom du niveau, porte scellée...), flottant devant les yeux.
	_msg = Label3D.new()
	_msg.font_size = 48
	_msg.outline_size = 12
	_msg.pixel_size = 0.0011
	_msg.no_depth_test = true
	_msg.render_priority = 12
	_msg.outline_render_priority = 11
	_msg.modulate = Color(0.95, 0.85, 0.75, 0.0)
	_msg.outline_modulate = Color(0, 0, 0, 0.0)
	_msg.position = Vector3(0, 0.08, -1.0)
	_msg.visible = false
	head.add_child(_msg)


## Cache l'arme et la vie pendant les menus.
func show_weapons(on: bool) -> void:
	gun.visible = on and weapon == 0
	axe.visible = on and weapon == 1
	_life.visible = on


## La manette droite (VR) : le menu vise avec.
func right_hand() -> XRController3D:
	return _right


## Mode testeur : vie illimitée (affiché sur la jauge de vie).
func set_testeur(on: bool = true) -> void:
	invincible = on
	if on:
		mortel = false
	_life_shown = -1
	_update_life()


## Cache la montre de mesure (fps, PV...) : pour les photos et vidéos.
func hide_hud() -> void:
	_hud.visible = false


## Affiche un message quelques secondes.
## Pour la vitrine (v36) : toutes les lettres que les messages peuvent utiliser.
## Sinon chaque lettre nouvelle est dessinée au moment où le message s'affiche,
## justement quand un monstre surgit : petit à-coup.
func vitrine_lettres(v: Vitrine) -> void:
	var l := _msg.duplicate(0) as Label3D
	l.text = "ABCDEFGHIJKLMNOPQRSTUVWXYZÀÉÈÊÇ\nabcdefghijklmnopqrstuvwxyz\nàâçéèêëîïôùûœ 0123456789\n.,:;!?'’\"()-+/%«»…"
	l.modulate.a = 1.0
	l.outline_modulate.a = 1.0
	l.visible = true
	v.texte(l)


func message(text: String, seconds: float) -> void:
	Rapport.evenement(text)
	_msg.text = text
	_msg_t = seconds
	_msg.visible = true
	print("[Message] ", text.replace("\n", " "))


## Fondu vers le noir (to = 1) ou depuis le noir (to = 0).
func fade(to: float, seconds: float) -> void:
	_fade.visible = true
	if to > 0.0:
		blood.clear()
	var tw := create_tween()
	tw.tween_property(_fade_mat, "albedo_color:a", to, seconds)
	await tw.finished
	_fade.visible = to > 0.0


func hurt(dmg: int) -> void:
	if dead or in_menu:
		return
	if invincible:
		# Mode testeur : on sent le coup (voile rouge, vibration), sans perdre de vie.
		_hurt_t = 0.3
		_hurt.visible = true
		if vr:
			_left.trigger_haptic_pulse(&"haptic", 0.0, 0.5, 0.1, 0.0)
		return
	_hp_f -= dmg
	hp = int(ceil(_hp_f))
	_since_hurt = 0.0
	_hurt_t = 0.5
	blood.splash(clampf(dmg / 20.0, 0.3, 1.0))
	Sons.play(&"coup", head.global_position, 0.0, 0.05)
	_hurt.visible = true
	if vr:
		_left.trigger_haptic_pulse(&"haptic", 0.0, 0.8, 0.2, 0.0)
		_right.trigger_haptic_pulse(&"haptic", 0.0, 0.8, 0.2, 0.0)
	if hp <= 0:
		if not mortel:
			print("[Joueur] Mort ! (mode test : on repart avec 100 PV)")
			revive()
			return
		print("[Joueur] Mort !")
		hp = 0
		_hp_f = 0.0
		dead = true
		died.emit()
	_update_life()


## Repart en pleine forme (après la mort, ou au début d'un niveau).
func revive() -> void:
	dead = false
	hp = 100
	_hp_f = 100.0
	_since_hurt = 99.0
	gun.refill()
	blood.clear()
	_hurt_t = 0.0
	_hurt.visible = false
	_update_life()


func _update_life() -> void:
	if _life == null or hp == _life_shown:
		return
	_life_shown = hp
	var bars := int(ceil(hp / 10.0))
	_life.text = "VIE " + "|".repeat(bars) + ".".repeat(10 - bars)
	if invincible:
		_life.text = "TESTEUR  vie illimitée"
	_life.modulate = Color(1.0, 0.2, 0.15) if hp <= 30 else (Color(1.0, 0.8, 0.3) if hp <= 60 else Color(0.6, 1.0, 0.6))


## Assis ou debout. Assis, en VR : la vue monte de (1,65 m - hauteur des
## yeux mesurée par le casque), entre 0 et 1,7 m ; 0,45 m si le casque ne
## donne pas encore la tête.
func set_assis(on: bool) -> void:
	Sauvegarde.assis = on
	if not vr or _origin == null:
		return
	var off := 0.0
	if on:
		var h := head.position.y
		off = clampf(EYES_STANDING - h, 0.0, 1.7) if head.position != Vector3.ZERO else 0.45
	_origin.position.y = off
	print("[Joueur] Mode %s : vue remontée de %.2f m (yeux mesurés à %.2f m)" % ["assis" if on else "debout", off, head.position.y])


## Tir à vide : on rappelle comment recharger.
func _on_gun_empty() -> void:
	if bench or rail:
		gun.reload()
		return
	if _reload_msg_t <= 0.0:
		_reload_msg_t = 6.0
		message("Plus de balles !\nApproche ta main gauche du pistolet" if vr else "Plus de balles ! R pour recharger", 2.0)


func _on_left_button(action: String) -> void:
	if action == "menu_button":
		pause_requested.emit()


func _on_right_button(action: String) -> void:
	if action == "trigger_click":
		_shoot()
	elif action == "ax_button":
		flashlight.visible = not flashlight.visible
	elif action == "by_button":
		switch_weapon(1 - weapon)


## Du sang gicle sur le visage. "from" = d'où il vient (pour le côté).
func blood_face(force: float, from: Vector3) -> void:
	var local := head.global_transform.affine_inverse() * from
	blood.splash(force, clampf(local.x * 2.0, -1.0, 1.0))


## Prend le pistolet (0) ou la hache (1).
func switch_weapon(w: int) -> void:
	if w == weapon:
		return
	weapon = w
	gun.visible = weapon == 0
	axe.set_active(weapon == 1)
	Sons.play(&"ricochet", gun.global_position, -18.0, 0.3)
	if vr:
		_right.trigger_haptic_pulse(&"haptic", 0.0, 0.3, 0.05, 0.0)
	_hud_t = 0.0


func _shoot() -> void:
	if in_menu or dead:
		return
	if weapon == 1:
		# En VR, la hache frappe d'elle-même quand on fait le geste.
		if not vr:
			axe.swing()
		return
	if gun.fire() and vr:
		_right.trigger_haptic_pulse(&"haptic", 0.0, 0.6, 0.06, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if vr or bench:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		rotate_y(-mm.relative.x * 0.0025)
		_pitch = clampf(_pitch - mm.relative.y * 0.0025, -1.4, 1.4)
		head.rotation.x = _pitch
	elif event is InputEventMouseButton and event.is_pressed():
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			switch_weapon(1 - weapon)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else:
				_shoot()
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		var k := (event as InputEventKey).physical_keycode
		if k == KEY_ESCAPE:
			pause_requested.emit()
		elif k == KEY_R and weapon == 0:
			gun.reload()
		elif k == KEY_F:
			flashlight.visible = not flashlight.visible
		elif k == KEY_1:
			switch_weapon(0)
		elif k == KEY_2:
			switch_weapon(1)
		elif k == KEY_Q:
			# Touche A sur un clavier français (Q sur un clavier anglais).
			switch_weapon(1 - weapon)
		elif k == KEY_E and on_hand.is_valid():
			on_hand.call("toggle", head, false)


func _process(delta: float) -> void:
	if vr and on_hand.is_valid():
		_poll_grip(_left)
		_poll_grip(_right)
	# La vie revient doucement après 6 s sans coup.
	_since_hurt += delta
	_reload_msg_t -= delta
	if not dead and _hp_f < 100.0 and _since_hurt > 6.0:
		_hp_f = minf(100.0, _hp_f + 4.0 * delta)
		hp = int(ceil(_hp_f))
		_update_life()
	if vr and _assis_t > 0.0:
		_assis_t -= delta
		if _assis_t <= 0.0:
			set_assis(Sauvegarde.assis)
	# Dans le wagon (assis, ça secoue) : le pistolet se recharge tout seul.
	if rail and weapon == 0 and gun.ammo <= 0 and not gun.reloading:
		gun.reload()
	# Recharger en VR : la main gauche vient toucher le pistolet.
	if vr and weapon == 0 and gun.ammo < Gun.MAG and not gun.reloading:
		if _left.global_position.distance_to(gun.global_position) < 0.16:
			if gun.reload():
				_left.trigger_haptic_pulse(&"haptic", 0.0, 0.4, 0.08, 0.0)
				_right.trigger_haptic_pulse(&"haptic", 0.0, 0.4, 0.08, 0.0)
	if _hurt_t > 0.0:
		_hurt_t -= delta
		_hurt_mat.albedo_color.a = clampf(_hurt_t, 0.0, 0.5)
		if _hurt_t <= 0.0:
			_hurt.visible = false
	elif hp <= 30 and not dead:
		# Presque mort : le bord de la vue bat en rouge.
		_hurt.visible = true
		_hurt_mat.albedo_color.a = 0.12 + 0.1 * sin(Time.get_ticks_msec() * 0.008)
	elif _hurt.visible:
		_hurt.visible = false
	if _msg_t > 0.0:
		_msg_t -= delta
		var a := clampf(_msg_t / 0.6, 0.0, 1.0)
		_msg.modulate.a = a
		_msg.outline_modulate.a = a
		if _msg_t <= 0.0:
			_msg.visible = false
	_hud_t -= delta
	if _hud_t <= 0.0:
		_hud_t = 0.5
		_hud.text = "%d fps  %.1f ms\nPV %d  zombies %d\nfile %d  %s" % [
			Engine.get_frames_per_second(), 1000.0 / maxf(1.0, Engine.get_frames_per_second()),
			hp, Zombie.active.size(), Streamer.pending_count(), "HACHE" if weapon == 1 else "pistolet"]


func _physics_process(delta: float) -> void:
	if frozen:
		velocity = Vector3.ZERO
		return
	if rail:
		# Le wagon nous déplace (grand8.gd) : on ne fait que viser et tirer.
		velocity = Vector3.ZERO
		if bench:
			_bench_aim(delta)
		return
	var wish := Vector2.ZERO
	if vr:
		_keep_body_under_head()
		wish = _left.get_vector2("primary")
		_snap_turn(_right.get_vector2("primary").x)
	elif bench:
		wish = Vector2(0, 1)
		_bench_aim(delta)
	else:
		if Input.is_physical_key_pressed(KEY_W): wish.y += 1
		if Input.is_physical_key_pressed(KEY_S): wish.y -= 1
		if Input.is_physical_key_pressed(KEY_A): wish.x -= 1
		if Input.is_physical_key_pressed(KEY_D): wish.x += 1

	var fwd := -head.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := head.global_basis.x
	right.y = 0.0
	right = right.normalized()
	var move := (fwd * wish.y + right * wish.x).limit_length(1.0) * SPEED
	if bench and guide.is_valid():
		# Mode test dans le donjon : on suit le chemin vers la sortie.
		var to: Vector3 = (guide.call(global_position) as Vector3) - global_position
		to.y = 0.0
		move = to.normalized() * SPEED if to.length() > 0.3 else Vector3.ZERO
		# Face au boss : on garde ses distances pour viser ses points faibles.
		var b := Boss.current
		if b and not b.dead:
			var away := global_position - b.global_position
			away.y = 0.0
			if away.length() < 7.0:
				var dir := away.normalized()
				# Ne pas sortir de l'arène : on tourne autour de lui.
				if b.donjon.zone_index_at(global_position + dir * 1.5) != b.zone:
					dir = dir.cross(Vector3.UP)
					if b.donjon.zone_index_at(global_position + dir * 1.5) != b.zone:
						dir = -dir
				move = dir * SPEED
				to = -away
		if move != Vector3.ZERO:
			rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 4.0 * delta)
	velocity.x = move.x
	velocity.z = move.z
	velocity.y = -0.1 if is_on_floor() else velocity.y - GRAVITY * delta
	var before := global_position
	move_and_slide()
	# Bruits de pas tous les 0,75 m parcourus.
	var moved := global_position - before
	moved.y = 0.0
	_step_dist += moved.length()
	if _step_dist > 0.75 and is_on_floor():
		_step_dist = 0.0
		Sons.play(&"pas", global_position, -8.0, 0.1)


## Gâchette de saisie (grip) : on lit sa valeur, plus fiable que les noms
## de boutons qui changent selon les manettes. Serrer = prendre / utiliser,
## relâcher = poser.
func _poll_grip(hand: XRController3D) -> void:
	var g := hand.get_float("grip")
	var was: bool = _grip.get(hand, false)
	if not was and g > 0.7:
		_grip[hand] = true
		on_hand.call("press", hand, true)
	elif was and g < 0.4:
		_grip[hand] = false
		on_hand.call("release", hand, true)


## En VR, le joueur peut marcher dans sa pièce : on garde le corps
## (la capsule de collision) sous la tête.
func _keep_body_under_head() -> void:
	var off := head.global_position - global_position
	off.y = 0.0
	if off.length_squared() > 0.0025:
		global_position += off
		_origin.global_position -= off


func _snap_turn(x: float) -> void:
	if absf(x) < 0.3:
		_snap_ready = true
		return
	if not _snap_ready or absf(x) < 0.7:
		return
	_snap_ready = false
	var pivot := head.global_position
	var angle := deg_to_rad(-SNAP_DEG * signf(x))
	global_transform = global_transform.translated(-pivot).rotated(Vector3.UP, angle).translated(pivot)


## Mode test automatique : vise le zombie le plus proche et tire.
func _bench_aim(delta: float) -> void:
	var best: Zombie = null
	var best_d := 22.0
	var space := get_world_3d().direct_space_state
	for z in Zombie.active:
		var d := z.global_position.distance_to(global_position)
		if d >= best_d or not z.awake:
			continue
		# Seulement s'il est en vue (pas derrière un mur ou une porte fermée).
		var q := PhysicsRayQueryParameters3D.create(head.global_position, z.aim_point(), 1)
		if space.intersect_ray(q).is_empty():
			best_d = d
			best = z
	var target := Vector3.ZERO
	var has_target := false
	if best:
		target = best.aim_point()
		has_target = true
	# Tout près : la hache (et elle ne fait pas de bruit) ; sinon le pistolet.
	switch_weapon(1 if best and best_d < 1.9 else 0)
	# Le boss : on vise son point faible, sauf si un zombie est tout près.
	var b := Boss.current
	if b and not b.dead and (best == null or best_d > 5.0):
		var ap := b.aim_point()
		if ap.distance_to(head.global_position) < 25.0:
			var qb := PhysicsRayQueryParameters3D.create(head.global_position, ap, 1)
			if space.intersect_ray(qb).is_empty():
				target = ap
				has_target = true
	# La Bête du grand huit : son point faible, dès qu'elle est devant.
	if best == null and Grand8.bete and Grand8.bete.en_combat():
		target = Grand8.bete.aim_point()
		has_target = true
	if has_target:
		var look := head.global_transform.looking_at(target, Vector3.UP)
		head.global_transform = head.global_transform.interpolate_with(look, 8.0 * delta)
		# Le pistolet est décalé sous la caméra : on le pointe lui aussi sur la cible.
		if weapon == 0 and gun.global_position.distance_to(target) > 0.5:
			gun.look_at(target, Vector3.UP)
		_bench_fire_t -= delta
		if _bench_fire_t <= 0.0:
			_bench_fire_t = 0.3
			_shoot()
	else:
		head.rotation = head.rotation.lerp(Vector3.ZERO, 4.0 * delta)
		if gun.ammo < Gun.MAG / 2:
			gun.reload()            # au calme : on recharge
