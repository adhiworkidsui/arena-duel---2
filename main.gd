extends Node2D
# ARENA DUEL - Stage 1: offline gameplay vs bots
# PC: WASD move, mouse aim + left click shoot, 1-4 weapons, R reload, Space dash
# Phone: left thumb moves, right thumb aims (push far = fire), buttons on screen

const MAP := Vector2(3840, 2160)
const R := 22.0
const MATCH_TIME := 120.0
const NUM_BOTS := 5

var COLORS := [Color("ff5d5d"), Color("4da3ff"), Color("5dff8a"), Color("ffd24d"),
	Color("c77dff"), Color("ff9f4d"), Color("4dffe1"), Color("ff7de0")]
var BOT_NAMES := ["Arjun", "Rahul", "Anand", "Fahad", "Sreejith", "Midhun", "Vishnu"]

# mag 0 = unlimited ammo. Same stats for every player, no random spread.
var WEAPONS := [
	{"name": "Pistol", "interval": 0.40, "dmg": 34, "mag": 0, "reload": 0.0, "speed": 1100.0, "life": 0.8, "angles": [0.0]},
	{"name": "SMG", "interval": 0.08, "dmg": 12, "mag": 30, "reload": 1.6, "speed": 1200.0, "life": 0.7, "angles": [0.0]},
	{"name": "Shotgun", "interval": 0.90, "dmg": 20, "mag": 6, "reload": 2.2, "speed": 1000.0, "life": 0.35, "angles": [-0.2, -0.1, 0.0, 0.1, 0.2]},
	{"name": "Sniper", "interval": 1.30, "dmg": 100, "mag": 3, "reload": 2.5, "speed": 2600.0, "life": 1.2, "angles": [0.0]},
]

var walls: Array = []
var spawn_pts: Array = []
var players: Array = []
var bullets: Array = []
var feed: Array = []
var time_left := MATCH_TIME
var state := "play"
var over_t := 0.0
var cam: Camera2D
var hud: Control
var me := 0
var use_touch := false
var t_move := -1
var t_aim := -1
var mv_o := Vector2.ZERO
var mv_c := Vector2.ZERO
var am_o := Vector2.ZERO
var am_c := Vector2.ZERO
var hit_flash := 0.0
var shake := 0.0
var maps: Array = []
var map_i := 0
var banner_t := 0.0


func _ready() -> void:
	randomize()
	DisplayServer.screen_set_keep_on(true)
	make_maps()
	load_map(0)
	cam = Camera2D.new()
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = int(MAP.x)
	cam.limit_bottom = int(MAP.y)
	add_child(cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Control.new()
	hud.size = Vector2(1280, 720)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.draw.connect(_draw_hud)
	layer.add_child(hud)
	start_match()


# ---------------------------------------------------------------- setup

func make_maps() -> void:
	var pillars: Array = []
	for x in [450, 1000, 1500]:
		for y in [280, 780]:
			pillars.append(Rect2(x, y, 150, 150))
	# each map is ONE quadrant, mirrored 4 ways so no side is better
	maps = [
		{"name": "Crossroads", "center": Rect2(1820, 980, 200, 200), "rects": [
			Rect2(400, 250, 60, 400), Rect2(700, 480, 400, 60), Rect2(1000, 120, 60, 300),
			Rect2(200, 820, 500, 60), Rect2(1300, 680, 60, 340), Rect2(1500, 300, 300, 60),
			Rect2(800, 820, 60, 200), Rect2(1100, 900, 120, 120)]},
		{"name": "Pillar Park", "center": Rect2(1820, 980, 200, 200), "rects": pillars},
		{"name": "Corridors", "center": Rect2(1720, 980, 400, 200), "rects": [
			Rect2(350, 350, 800, 60), Rect2(350, 350, 60, 400), Rect2(900, 650, 60, 430),
			Rect2(1300, 200, 60, 500), Rect2(1300, 900, 500, 60), Rect2(600, 850, 200, 60)]},
		{"name": "Bunkers", "center": Rect2(1770, 930, 300, 300), "rects": [
			Rect2(250, 250, 300, 50), Rect2(250, 250, 50, 300), Rect2(800, 150, 60, 260),
			Rect2(700, 700, 400, 60), Rect2(1300, 450, 60, 300), Rect2(1350, 900, 300, 60)]},
	]


func load_map(i: int) -> void:
	map_i = i
	walls.clear()
	spawn_pts.clear()
	var m = maps[i]
	for r in m.rects:
		walls.append(r)
		walls.append(Rect2(MAP.x - r.position.x - r.size.x, r.position.y, r.size.x, r.size.y))
		walls.append(Rect2(r.position.x, MAP.y - r.position.y - r.size.y, r.size.x, r.size.y))
		walls.append(Rect2(MAP.x - r.position.x - r.size.x, MAP.y - r.position.y - r.size.y, r.size.x, r.size.y))
	walls.append(m.center)
	for gx in 8:
		for gy in 5:
			var c := Vector2(240 + gx * 480, 240 + gy * 420)
			if not hits_wall(c, R + 20.0):
				spawn_pts.append(c)


func new_round() -> void:
	load_map((map_i + 1) % maps.size())
	start_match()


func new_player(i: int, bot: bool, nm: String) -> Dictionary:
	return {"id": i, "name": nm, "bot": bot, "pos": Vector2.ZERO, "hp": 100, "alive": false,
		"wpn": 0, "ammo": [0, 30, 6, 3], "rel": 0.0, "cd": 0.0, "aim": Vector2.RIGHT,
		"kills": 0, "deaths": 0, "score": 0, "streak": 0, "shots": 0, "hits": 0,
		"resp": 0.0, "prot": 0.0, "dash": 0.0, "dashing": 0.0, "dvec": Vector2.ZERO,
		"mv": Vector2.ZERO, "fire": false, "killer": "", "think": 0.0, "target": -1,
		"los": false, "bw": 0, "strafe": 1.0, "lastpos": Vector2.ZERO, "detour": 0.0,
		"ddir": Vector2.ZERO}


func start_match() -> void:
	players.clear()
	bullets.clear()
	feed.clear()
	players.append(new_player(0, false, "You"))
	for i in NUM_BOTS:
		players.append(new_player(i + 1, true, BOT_NAMES[i]))
	for p in players:
		spawn(p)
	time_left = MATCH_TIME
	state = "play"
	over_t = 0.0
	banner_t = 3.0
	t_move = -1
	t_aim = -1


# ---------------------------------------------------------------- helpers

func hits_wall(p: Vector2, pad: float) -> bool:
	for w in walls:
		if pad == 0.0:
			if w.has_point(p):
				return true
		elif w.grow(pad).has_point(p):
			return true
	return false


func line_clear(a: Vector2, b: Vector2) -> bool:
	var steps: int = int(a.distance_to(b) / 40.0)
	for i in range(1, steps):
		if hits_wall(a.lerp(b, float(i) / float(steps)), 0.0):
			return false
	return true


func move_player(p, d: Vector2) -> void:
	var np: Vector2 = p.pos + Vector2(d.x, 0.0)
	if not hits_wall(np, R):
		p.pos = np
	np = p.pos + Vector2(0.0, d.y)
	if not hits_wall(np, R):
		p.pos = np
	p.pos = p.pos.clamp(Vector2(R, R), MAP - Vector2(R, R))


func acc(p) -> float:
	return float(p.hits) / maxf(1.0, float(p.shots))


func rank_less(x, y) -> bool:
	if x.score != y.score:
		return x.score > y.score
	var kx: float = float(x.kills) / maxf(1.0, float(x.deaths))
	var ky: float = float(y.kills) / maxf(1.0, float(y.deaths))
	if kx != ky:
		return kx > ky
	return acc(x) > acc(y)


func ranked() -> Array:
	var a: Array = players.duplicate()
	a.sort_custom(rank_less)
	return a


# ---------------------------------------------------------------- spawning

func spawn(p) -> void:
	# random spawn, but never close to an enemy or in an enemy's line of sight
	var order: Array = spawn_pts.duplicate()
	order.shuffle()
	var chosen: Vector2 = order[0]
	var found := false
	var far_d := -1.0
	var far_pt: Vector2 = order[0]
	for c in order:
		var nearest := 1e9
		for e in players:
			if e.id == p.id or not e.alive:
				continue
			nearest = minf(nearest, c.distance_to(e.pos))
		if nearest > far_d:
			far_d = nearest
			far_pt = c
		if nearest < 900.0:
			continue
		var seen := false
		for e in players:
			if e.id == p.id or not e.alive:
				continue
			if c.distance_to(e.pos) < 2000.0 and line_clear(c, e.pos):
				seen = true
				break
		if not seen:
			chosen = c
			found = true
			break
	if not found:
		chosen = far_pt
	p.pos = chosen
	p.alive = true
	p.hp = 100
	p.prot = 2.0
	p.rel = 0.0
	p.cd = 0.3
	p.dashing = 0.0
	for i in WEAPONS.size():
		p.ammo[i] = WEAPONS[i].mag


# ---------------------------------------------------------------- main loop

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	if state == "play":
		time_left -= dt
		if time_left <= 0.0:
			time_left = 0.0
			state = "over"
			over_t = 0.0
			t_move = -1
			t_aim = -1
		for p in players:
			update_player(p, dt)
		update_bullets(dt)
	else:
		over_t += dt
	for f in feed:
		f.t -= dt
	feed = feed.filter(func(f): return f.t > 0.0)
	hit_flash = maxf(0.0, hit_flash - dt)
	banner_t = maxf(0.0, banner_t - dt)
	shake = move_toward(shake, 0.0, dt * 30.0)
	var P = players[me]
	cam.position = P.pos
	cam.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake
	queue_redraw()
	hud.queue_redraw()


func update_player(p, dt: float) -> void:
	if not p.alive:
		p.resp -= dt
		if p.resp <= 0.0:
			spawn(p)
		return
	p.cd = maxf(0.0, p.cd - dt)
	p.prot = maxf(0.0, p.prot - dt)
	p.dash = maxf(0.0, p.dash - dt)
	if p.rel > 0.0:
		p.rel -= dt
		if p.rel <= 0.0:
			p.ammo[p.wpn] = WEAPONS[p.wpn].mag
	if p.bot:
		bot_think(p, dt)
	else:
		human_input(p)
	if p.dashing > 0.0:
		p.dashing -= dt
		move_player(p, p.dvec * 1000.0 * dt)
	else:
		move_player(p, p.mv * 320.0 * dt)
	if p.fire:
		try_shoot(p)


func human_input(p) -> void:
	var mv := Vector2.ZERO
	var fire := false
	if use_touch:
		if t_move != -1:
			mv = ((mv_c - mv_o) / 70.0).limit_length(1.0)
		if t_aim != -1:
			var a: Vector2 = am_c - am_o
			if a.length() > 12.0:
				p.aim = a.normalized()
			fire = a.length() > 45.0
	else:
		mv = Vector2(
			int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A)),
			int(Input.is_key_pressed(KEY_S)) - int(Input.is_key_pressed(KEY_W))).limit_length(1.0)
		var m: Vector2 = get_global_mouse_position() - p.pos
		if m.length() > 5.0:
			p.aim = m.normalized()
		fire = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	p.mv = mv
	p.fire = fire


func bot_think(p, dt: float) -> void:
	p.think -= dt
	if p.think <= 0.0:
		p.think = 0.25
		var best := -1
		var bd := 1e9
		for e in players:
			if e.id == p.id or not e.alive:
				continue
			var d: float = p.pos.distance_to(e.pos)
			if d < bd:
				bd = d
				best = e.id
		p.target = best
		if best != -1:
			p.los = line_clear(p.pos, players[best].pos)
		p.strafe = 1.0 if randf() > 0.5 else -1.0
		if bd > 1100.0:
			p.bw = 3
		elif bd < 250.0:
			p.bw = 2
		elif bd < 600.0:
			p.bw = 1
		else:
			p.bw = 0
		if p.mv.length() > 0.5 and p.pos.distance_to(p.lastpos) < 25.0:
			p.detour = 0.7
			p.ddir = Vector2.from_angle(randf() * TAU)
		p.lastpos = p.pos
	if p.target == -1 or not players[p.target].alive:
		p.mv = Vector2.ZERO
		p.fire = false
		return
	var t = players[p.target]
	var to: Vector2 = t.pos - p.pos
	var dist: float = to.length()
	var want: Vector2 = to.normalized()
	var ang: float = p.aim.angle_to(want)
	p.aim = p.aim.rotated(clampf(ang, -2.8 * dt, 2.8 * dt))
	var mv: Vector2 = Vector2(-want.y, want.x) * p.strafe * 0.6
	if dist > 450.0:
		mv += want
	elif dist < 200.0:
		mv -= want
	if p.detour > 0.0:
		p.detour -= dt
		mv = p.ddir
	p.mv = mv.limit_length(1.0)
	if p.wpn != p.bw:
		set_weapon(p, p.bw)
	p.fire = p.los and absf(ang) < 0.1 and dist < 1500.0
	if WEAPONS[p.wpn].mag > 0 and p.ammo[p.wpn] <= 0:
		start_reload(p)


# ---------------------------------------------------------------- weapons

func set_weapon(p, i: int) -> void:
	if p.wpn != i and p.alive:
		p.wpn = i
		p.rel = 0.0
		p.cd = 0.25


func start_reload(p) -> void:
	var w = WEAPONS[p.wpn]
	if w.mag > 0 and p.rel <= 0.0 and p.ammo[p.wpn] < w.mag:
		p.rel = w.reload


func do_dash(p) -> void:
	if p.alive and p.dash <= 0.0 and p.mv.length() > 0.1:
		p.dash = 3.0
		p.dashing = 0.15
		p.dvec = p.mv.normalized()


func try_shoot(p) -> void:
	var w = WEAPONS[p.wpn]
	if p.cd > 0.0 or p.rel > 0.0:
		return
	if w.mag > 0 and p.ammo[p.wpn] <= 0:
		start_reload(p)
		return
	p.cd = w.interval
	p.prot = 0.0
	if w.mag > 0:
		p.ammo[p.wpn] -= 1
	for a in w.angles:
		var dir: Vector2 = p.aim.rotated(a)
		bullets.append({"pos": p.pos + dir * (R + 6.0), "vel": dir * w.speed, "life": w.life,
			"dmg": w.dmg, "owner": p.id, "wpn": p.wpn})
		p.shots += 1
	if p.id == me:
		shake = 6.0 if p.wpn == 2 else 2.0
	if w.mag > 0 and p.ammo[p.wpn] <= 0:
		start_reload(p)


func update_bullets(dt: float) -> void:
	var keep: Array = []
	for b in bullets:
		b.life -= dt
		var dead: bool = b.life <= 0.0
		var dist: float = b.vel.length() * dt
		var n: int = maxi(1, int(ceil(dist / 20.0)))
		var k := 0
		while k < n and not dead:
			k += 1
			b.pos += b.vel * dt / float(n)
			if b.pos.x < 0.0 or b.pos.y < 0.0 or b.pos.x > MAP.x or b.pos.y > MAP.y or hits_wall(b.pos, 0.0):
				dead = true
				break
			for p in players:
				if p.id == b.owner or not p.alive or p.prot > 0.0:
					continue
				if p.pos.distance_to(b.pos) < R + 3.0:
					apply_hit(p, b)
					dead = true
					break
		if not dead:
			keep.append(b)
	bullets = keep


func apply_hit(v, b) -> void:
	var atk = players[b.owner]
	atk.hits += 1
	v.hp -= b.dmg
	if atk.id == me:
		hit_flash = 0.15
	if v.id == me:
		shake = 8.0
	if v.hp <= 0:
		var bounty: bool = v.streak >= 5
		v.alive = false
		v.deaths += 1
		v.streak = 0
		v.resp = 2.0
		v.killer = atk.name
		atk.kills += 1
		atk.streak += 1
		atk.score += (3 if bounty else 1)
		var txt: String = "%s  >  %s  [%s]" % [atk.name, v.name, WEAPONS[b.wpn].name]
		if bounty:
			txt += "  BOUNTY +3"
		feed.append({"t": 5.0, "text": txt})
		if feed.size() > 5:
			feed.pop_front()


# ---------------------------------------------------------------- input

func buttons() -> Array:
	var b := []
	for i in 4:
		b.append({"id": "w%d" % i, "c": Vector2(1040 + i * 58, 40), "r": 26.0})
	b.append({"id": "rl", "c": Vector2(1190, 330), "r": 38.0})
	b.append({"id": "dash", "c": Vector2(90, 330), "r": 38.0})
	return b


func button_at(pos: Vector2) -> String:
	for b in buttons():
		if pos.distance_to(b.c) <= b.r + 8.0:
			return b.id
	return ""


func press_button(id: String) -> void:
	var P = players[me]
	if id.begins_with("w"):
		set_weapon(P, int(id.substr(1)))
	elif id == "rl":
		start_reload(P)
	elif id == "dash":
		do_dash(P)


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		use_touch = true
		if state == "over":
			if e.pressed and over_t > 1.5:
				new_round()
			return
		if e.pressed:
			var b := button_at(e.position)
			if b != "":
				press_button(b)
				return
			if e.position.x < 640.0 and t_move == -1:
				t_move = e.index
				mv_o = e.position
				mv_c = e.position
			elif e.position.x >= 640.0 and t_aim == -1:
				t_aim = e.index
				am_o = e.position
				am_c = e.position
		else:
			if e.index == t_move:
				t_move = -1
			elif e.index == t_aim:
				t_aim = -1
	elif e is InputEventScreenDrag:
		if e.index == t_move:
			mv_c = e.position
		elif e.index == t_aim:
			am_c = e.position
	elif e is InputEventMouseButton:
		if e.pressed and state == "over" and over_t > 1.5 and not use_touch:
			new_round()
	elif e is InputEventKey:
		if e.pressed and not e.echo:
			var P = players[me]
			match e.keycode:
				KEY_1: set_weapon(P, 0)
				KEY_2: set_weapon(P, 1)
				KEY_3: set_weapon(P, 2)
				KEY_4: set_weapon(P, 3)
				KEY_SPACE: do_dash(P)
				KEY_R:
					if state == "over":
						if over_t > 1.5:
							new_round()
					else:
						start_reload(P)


# ---------------------------------------------------------------- drawing (world)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, MAP), Color("1b2230"))
	for x in range(0, int(MAP.x) + 1, 160):
		draw_line(Vector2(x, 0), Vector2(x, MAP.y), Color(1, 1, 1, 0.04), 2.0)
	for y in range(0, int(MAP.y) + 1, 160):
		draw_line(Vector2(0, y), Vector2(MAP.x, y), Color(1, 1, 1, 0.04), 2.0)
	draw_rect(Rect2(Vector2.ZERO, MAP), Color("5b6b8a"), false, 8.0)
	for w in walls:
		draw_rect(w, Color("3d4b66"))
		draw_rect(w, Color("6b7fa6"), false, 3.0)
	for b in bullets:
		draw_line(b.pos, b.pos - b.vel.normalized() * 18.0, Color("ffe27a"), 4.0)
	var f := ThemeDB.fallback_font
	for p in players:
		if not p.alive:
			continue
		draw_circle(p.pos, R, COLORS[p.id % 8])
		draw_line(p.pos, p.pos + p.aim * (R + 14.0), Color.WHITE, 6.0)
		if p.prot > 0.0:
			draw_arc(p.pos, R + 8.0, 0.0, TAU, 32, Color(0.5, 1, 1, 0.9), 3.0)
		if p.streak >= 5:
			draw_arc(p.pos, R + 14.0, 0.0, TAU, 32, Color("ffd400"), 4.0)
		draw_string(f, p.pos + Vector2(-50, -R - 22), p.name, HORIZONTAL_ALIGNMENT_CENTER, 100, 16)
		var frac: float = clampf(p.hp / 100.0, 0.0, 1.0)
		draw_rect(Rect2(p.pos + Vector2(-24, -R - 14), Vector2(48, 6)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(p.pos + Vector2(-24, -R - 14), Vector2(48.0 * frac, 6)), Color(1.0 - frac, frac, 0.2))


# ---------------------------------------------------------------- drawing (HUD)

func _draw_hud() -> void:
	var f := ThemeDB.fallback_font
	var P = players[me]
	var white := Color.WHITE

	# minimap
	var ms: float = 240.0 / MAP.x
	hud.draw_rect(Rect2(12, 12, MAP.x * ms, MAP.y * ms), Color(0, 0, 0, 0.55))
	for w in walls:
		hud.draw_rect(Rect2(12.0 + w.position.x * ms, 12.0 + w.position.y * ms,
			maxf(w.size.x * ms, 1.5), maxf(w.size.y * ms, 1.5)), Color(0.55, 0.65, 0.85, 0.8))
	for p in players:
		if not p.alive:
			continue
		var mp: Vector2 = Vector2(12, 12) + p.pos * ms
		if p.id == me:
			hud.draw_circle(mp, 4.0, white)
		elif p.streak >= 5:
			hud.draw_circle(mp, 5.0, Color("ffd400"))
		elif p.pos.distance_to(P.pos) < 1200.0:
			hud.draw_circle(mp, 3.0, Color("ff4d4d"))

	# timer
	var secs: int = int(time_left)
	hud.draw_string(f, Vector2(540, 36), "%d:%02d" % [secs / 60, secs % 60], HORIZONTAL_ALIGNMENT_CENTER, 200, 32, white)

	# map name
	hud.draw_string(f, Vector2(540, 58), maps[map_i].name, HORIZONTAL_ALIGNMENT_CENTER, 200, 16, Color(1, 1, 1, 0.7))
	if banner_t > 0.0 and state == "play":
		hud.draw_string(f, Vector2(340, 230), maps[map_i].name, HORIZONTAL_ALIGNMENT_CENTER, 600, 48, Color(1, 1, 1, clampf(banner_t, 0.0, 1.0)))

	# kill feed
	for i in feed.size():
		hud.draw_string(f, Vector2(14, 175 + i * 22), feed[i].text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
			Color(1, 1, 1, clampf(feed[i].t, 0.0, 1.0)))

	# live scoreboard
	var r := ranked()
	for i in mini(4, r.size()):
		hud.draw_string(f, Vector2(1030, 100 + i * 24), "%d. %s  %d" % [i + 1, r[i].name, r[i].score],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 18, COLORS[r[i].id % 8])

	# weapon + ammo + hp
	var w = WEAPONS[P.wpn]
	var ammo_txt: String = "INF" if w.mag == 0 else "%d / %d" % [P.ammo[P.wpn], w.mag]
	if P.rel > 0.0:
		ammo_txt = "RELOADING"
	hud.draw_string(f, Vector2(440, 662), "%s    %s" % [w.name, ammo_txt], HORIZONTAL_ALIGNMENT_CENTER, 400, 22, white)
	hud.draw_rect(Rect2(440, 675, 400, 14), Color(0, 0, 0, 0.6))
	hud.draw_rect(Rect2(440, 675, 400.0 * clampf(P.hp / 100.0, 0.0, 1.0), 14), Color("5dff8a"))

	# hit marker
	if hit_flash > 0.0:
		var c: Vector2 = Vector2(640, 360) + P.aim * 60.0
		hud.draw_line(c + Vector2(-8, -8), c + Vector2(8, 8), Color("ff4d4d"), 3.0)
		hud.draw_line(c + Vector2(-8, 8), c + Vector2(8, -8), Color("ff4d4d"), 3.0)

	# on-screen buttons and sticks (touch)
	if use_touch:
		for b in buttons():
			var on: bool = b.id == "w%d" % P.wpn
			var alpha: float = 0.55 if on else 0.25
			if b.id == "dash" and P.dash > 0.0:
				alpha = 0.1
			hud.draw_circle(b.c, b.r, Color(1, 1, 1, alpha))
			var label: String = "R" if b.id == "rl" else ("D" if b.id == "dash" else str(int(b.id.substr(1)) + 1))
			hud.draw_string(f, b.c + Vector2(-b.r, 8), label, HORIZONTAL_ALIGNMENT_CENTER, b.r * 2.0, 22, white)
		if t_move != -1:
			hud.draw_arc(mv_o, 70.0, 0.0, TAU, 40, Color(1, 1, 1, 0.3), 3.0)
			hud.draw_circle(mv_o + (mv_c - mv_o).limit_length(70.0), 28.0, Color(1, 1, 1, 0.35))
		if t_aim != -1:
			hud.draw_arc(am_o, 70.0, 0.0, TAU, 40, Color(1, 0.6, 0.6, 0.3), 3.0)
			hud.draw_circle(am_o + (am_c - am_o).limit_length(70.0), 28.0, Color(1, 0.6, 0.6, 0.35))

	# dead overlay
	if not P.alive and state == "play":
		hud.draw_string(f, Vector2(340, 300), "Killed by %s" % P.killer, HORIZONTAL_ALIGNMENT_CENTER, 600, 34, white)
		hud.draw_string(f, Vector2(340, 340), "Respawning in %.1f" % maxf(P.resp, 0.0), HORIZONTAL_ALIGNMENT_CENTER, 600, 22, white)

	# podium / results
	if state == "over":
		hud.draw_rect(Rect2(0, 0, 1280, 720), Color(0, 0, 0, 0.78))
		hud.draw_string(f, Vector2(340, 110), "MATCH OVER", HORIZONTAL_ALIGNMENT_CENTER, 600, 52, white)
		var medal := [Color("ffd700"), Color("c0c0c0"), Color("cd7f32")]
		for i in mini(8, r.size()):
			var p = r[i]
			var col: Color = medal[i] if i < 3 else Color(1, 1, 1, 0.8)
			var line: String = "%d.  %s    score %d    K/D %d/%d    acc %d%%" % [i + 1, p.name, p.score, p.kills, p.deaths, int(acc(p) * 100.0)]
			hud.draw_string(f, Vector2(300, 190 + i * 48), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 30 if i < 3 else 22, col)
		if over_t > 1.5:
			hud.draw_string(f, Vector2(340, 640), "Next map: %s   -   tap or press R to play" % maps[(map_i + 1) % maps.size()].name, HORIZONTAL_ALIGNMENT_CENTER, 600, 24, white)
