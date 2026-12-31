extends Node

# Syncro Sim 1.11 used one continuous loop at a reference speed of 1,800 rpm.
# AFN is a cycle-smoothed, bass-weighted version of that exact recording.
const JX := preload("res://sound/diesel.wav")
const AFN := preload("res://sound/afn.res")
const JX_CRANK := preload("res://sound/jx_crank.res")
const AFN_CRANK := preload("res://sound/afn_crank.res")
const JX_FIRE := preload("res://sound/jx_fire.res")
const AFN_FIRE := preload("res://sound/afn_fire.res")

var starter: AudioStreamPlayer
var fire: AudioStreamPlayer
var key: AudioStreamPlayer
var click: AudioStreamPlayer
var motor: AudioStreamPlayer
var bands: Array[AudioStreamPlayer] = []
var _fire_mix := 0.0
var pitch_scale: float:
    get: return motor.pitch_scale if motor.playing else 0.0
var volume_db: float:
    get: return motor.volume_db if motor.playing else -80.0
var playing: bool:
    get: return motor.playing

func _voice(clip: AudioStreamWAV) -> AudioStreamPlayer:
    var player := AudioStreamPlayer.new()
    player.stream = clip
    add_child(player)
    return player

func _init():
    motor = _voice(JX)
    starter = _voice(JX_CRANK)
    fire = _voice(JX_FIRE)
    key = _voice(preload("res://sound/key_turn.res"))
    key.volume_db = -7.0
    click = _voice(preload("res://sound/clunk.wav"))
    click.volume_db = -11.0
    bands.append(motor)

func turn_key(on: bool):
    if not on: stop()
    key.pitch_scale = 1.0 if on else 0.93
    key.play()

func shift(neutral: bool):
    click.pitch_scale = 1.13 if neutral else 0.82
    click.play()

func stop_crank():
    if starter.playing: starter.stop()

func _stop_running():
    _fire_mix = 0.0
    if fire.playing: fire.stop()
    if motor.playing: motor.stop()

func stop():
    key.stop()
    click.stop()
    stop_crank()
    _stop_running()

func _crank(m, dt: float):
    # The pinion engages once, then the sample loops only the turning engine.
    # Follow the tachometer, smoothing out individual compression strokes
    # already audible in the recording.
    var pitch := clampf(0.82 + (m.rpm - 90.0) * 0.0028, 0.73, 1.35)
    pitch *= lerpf(1.0, 0.57, m.weakness) * sqrt(m.tone)
    starter.volume_db = -7.5 - m.weakness * 12.0
    if starter.playing:
        starter.pitch_scale = lerpf(starter.pitch_scale, pitch, 1.0 - exp(-dt * 9.0))
        return
    var clip: AudioStreamWAV = AFN_CRANK if m.family == "TDI" else JX_CRANK
    starter.stream = clip
    starter.pitch_scale = pitch
    # Unmuting halfway through a crank must not retrigger the solenoid.
    var offset := float(clip.loop_begin) / clip.mix_rate if m.phase_time > 0.4 else 0.0
    starter.play(offset)

func _catch(m):
    # A cold crank, released key or failed engine never reaches this edge.
    fire.stream = AFN_FIRE if m.family == "TDI" else JX_FIRE
    fire.pitch_scale = m.tone
    fire.volume_db = -7.5
    fire.play()
    _fire_mix = 1.0

func _settle(m):
    # Fade from the recorded catch into the original running sound. Bring
    # the live loop forward if the driver revs before the flare has settled.
    var fade := maxf(smoothstep(0.08, 0.57, m.phase_time),
                     smoothstep(90.0, 480.0, absf(m.rpm - m.idle)))
    _fire_mix = minf(_fire_mix, 1.0 - fade) if fire.playing else 0.0
    if _fire_mix < 0.001:
        _fire_mix = 0.0
        fire.stop()
        return
    var angle := _fire_mix * PI * 0.5
    fire.volume_db = -7.5 + linear_to_db(sin(angle))
    motor.volume_db += linear_to_db(maxf(0.05, cos(angle)))
    motor.pitch_scale *= 1.0 + _fire_mix * (0.16 if m.family == "TDI" else 0.23)

func update(m, gas: float, dt: float):
    if m.state != "running":
        _stop_running()
        if m.state == "cranking": _crank(m, dt)
        else: stop_crank()
        return
    if starter.playing:
        stop_crank()
        _catch(m)

    # The motor resolves Auto and custom presets and supplies the TDI's
    # deeper tone. Apply the factor once, even after changing vans.
    var clip: AudioStreamWAV = AFN if m.family == "TDI" else JX
    if motor.stream != clip:
        motor.stop()
        motor.stream = clip
    motor.pitch_scale = clampf(m.tone * m.rpm / 1800.0 * sqrt(m.cylinders / 4.0), 0.23, 4.2)
    motor.volume_db = -15.0 + gas * 5.0 + m._boost * 1.8 - m.stutter * 5.0
    if _fire_mix > 0.0: _settle(m)
    if not motor.playing: motor.play()
