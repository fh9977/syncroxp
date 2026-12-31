extends RefCounted

const TEAL = Color("#46edcf")
const BUTTON = Rect2(356, 8, 201, 56)
const LAP = preload("res://werk_road.gd").LENGTH
var qualified = false
var guide = preload("res://werk_guide.gd").new()
var briefing = preload("res://werk_briefing.gd").new()
var guided = false
var summary = false
var lap = 1
var last_time = 0.0
var stuck = 0.0
var best_s = 0.0
var notice = ""
var notice_age = 0.0

func start(c, with_guide: bool):
	guided = with_guide
	c.m.guided_training = guided
	summary = false
	lap = 1
	last_time = 0.0
	stuck = 0.0
	best_s = 0.0
	notice = ""
	notice_age = 0.0
	guide.reset(c)
	briefing.active = false
	if guided: briefing.start(c)

func show_leave_menu(c):
	summary = true
	c.pause_drive(true)

func recover(c):
	if briefing.active:
		c.begin_drive(0.0, false)
		briefing.start(c)
		return
	var sim = c.sim
	var m = c.m
	var local = fposmod(sim.progress, LAP)
	var marker = sim.progress - local
	if guided and local < 310.0 and guide.completed_gears < 4:
		marker = 0.0
	elif local >= 438.0 and local < 483.0: marker += 438.0
	elif local >= 409.0 and local < 438.0: marker += 408.0
	elif local >= 380.0 and local < 409.0: marker += 379.0
	elif local >= 347.0 and local < 380.0: marker += 345.0
	elif local >= 312.0 and local < 347.0: marker += 310.0
	elif sim.progress < 0.0 and sim.progress > -30.0: marker = 0.0
	else: marker += maxf(0.0, local - 4.0)
	var settings = [m.coupled, m.front_lock, m.rear_lock, sim.elapsed]
	var keep_off = guided and not guide.started
	c.clear_input()
	c.pending.fill(-1.0)
	sim.restart(marker, true)
	m.guided_training = guided
	sim.elapsed = settings[3]
	sim.recoveries += 1
	m.coupled = settings[0]
	m.front_lock = settings[1]
	m.rear_lock = settings[2]
	m.state = "off" if keep_off else "running"
	m.rpm = 0.0 if keep_off else m.idle
	m.charged = not keep_off
	c.hb_motion = 1.0
	c.ignition_turn = 0.0 if keep_off else 1.0
	c.view_adjusted = not keep_off
	stuck = 0.0
	best_s = marker
	if guided:
		guide.recover(c)
		guide.update(c, 0.0)
	notice = "Repaired. No penalty in training."
	notice_age = 1.7

func prompt(c):
	if not guided: return ""
	if briefing.active: return briefing.prompt()
	if notice_age > 0.0: return notice
	if c.notice_time > 0.0 and c.notice == c.m.shift_error and c.notice != "": return c.notice
	return guide.prompt(c)

func pedals(c, gas, brake, dt):
	if guided: return guide.pedals(c, gas, brake, dt)
	return Vector2(gas, brake)

func tick(c, dt):
	var sim = c.sim
	var m = c.m
	notice_age = maxf(0.0, notice_age - dt)
	if sim.progress >= lap * LAP:
		lap += 1
		last_time = sim.elapsed
	var pinned = m.state == "running" and not m.handbrake and c.gas > 0.24 and c.brake < 0.05 and not m.clutch and m.gear not in ["N", "R"] and (m.speed < 0.45 or sim.rail_contact)
	if sim.progress > best_s + 0.65:
		best_s = sim.progress
		stuck = 0.0
	stuck = stuck + dt if pinned or m.state == "stalled" else 0.0

	if not guided: return
	if m.failure != "": recover(c)
	guide.update(c, dt)
	if guide.done:
		qualified = true
		c.save_settings()
		c.fade_to_stages()

func draw(c):
	if guided: guide.draw(c)
	else:
		var section = c.sim.road.NAMES[c.sim.road.section(c.sim.progress)]
		c.label("SYNCRO EXPERIENCE    /    " + section.to_upper(), Vector2(900, 24), 26, c.WHITE, true, 5)
		var status = "ENGINE FAILED    •    RESET VAN" if c.m.failure == "heat" else ("RESET VAN    •    RECOVERY" if c.m.failure != "" else "FREE PRACTICE     •     LAP %02d" % lap)
		c.label(status, Vector2(900, 59), 20, c.AMBER if c.m.failure != "" else TEAL, true, 4)
		c.label(c.formatted(maxf(0.0, c.sim.elapsed - last_time)), c.TIMER, 26, c.WHITE, true, 5)
	if not c.paused and not briefing.active:
		c.panel(BUTTON, Color("#102e2def"))
		c.type_at(c.PRINT, "SKIP TUTORIAL" if guided else "RESET VAN", BUTTON.get_center().x, 34, 28, TEAL)

func result(c):
	c.panel(Rect2(399, 176, 1002, 456), Color("#0c2225f7"))
	c.flag(467, 225, 11, 7)
	c.type_at(c.PRINT, "SYNCRO EXPERIENCE     /     4×4 TRAINING", 573, 241, 31, TEAL, true)
	c.type_at(c.DISPLAY, "Leave training?", 900, 338, 88, c.PAPER)
	c.button("resume_werk", "Resume training", 461, 449, 329, true)
	if qualified: c.button("again", "Practice", 808, 449, 242)
	else: c.button("tutorial", "Restart", 808, 449, 242)
	c.button("home", "Main Menu", 1068, 449, 271)
