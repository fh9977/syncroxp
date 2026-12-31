# Run from the repository with python3 tools/test.py starter
extends SceneTree
const EngineAudio = preload("res://engine_audio.gd")
const Motor = preload("res://motor.gd")
const Spec = preload("res://spec.gd")
const DT = 1.0 / 60.0
var sound = EngineAudio.new()
var m = Motor.new()
var checks := 0
var bad := 0

func verify(ok, label):
    checks += 1
    if not ok:
        bad += 1
        print("Failure: ", label)

func _initialize():
    run.call_deferred()

func tick(n: int, gas: float=0.0):
    for i in n:
        m.step(DT, gas, 0.0, 0.0, [1.0,1.0,1.0,1.0])
        sound.update(m, gas, DT)

func start_attempt(tdi):
    m.reset()
    m.configure(Spec.stock() if tdi else Spec.jagdwagen())
    sound.stop()
    verify(m.start(), "ignition")
    sound.turn_key(true)
    verify(sound.key.playing and m.glowing() and not sound.playing,"key only")
    tick(110)
    verify(not m.glowing() and m.key_down(), "glow complete")
    tick(1)
    verify(m.state=="cranking" and sound.starter.playing and not sound.playing, "cranking")
    var crank: AudioStreamWAV = sound.starter.stream
    verify(crank==(sound.AFN_CRANK if tdi else sound.JX_CRANK), "starter family")
    verify(crank.loop_begin==9840 and crank.loop_end*2+4==crank.data.size() and crank.loop_mode==AudioStreamWAV.LOOP_FORWARD,"loop excludes solenoid")
    var initial_pitch=sound.starter.pitch_scale
    tick(118)
    verify(m.state=="cranking" and not sound.fire.playing and sound.starter.playing, "no early combustion")
    verify(sound.starter.pitch_scale > initial_pitch + .3, "crank speed builds")
    tick(1)
    verify(m.state=="running" and sound.playing and sound.fire.playing and not sound.starter.playing, "catch at t=2s")
    verify(sound.fire.stream==(sound.AFN_FIRE if tdi else sound.JX_FIRE), "catch family")
    verify(sound.motor.stream==(sound.AFN if tdi else sound.JX), "idle family")

func run():
    root.add_child(sound)
    for tdi in [true,false]:
        print("Testing ", "TDI" if tdi else "JX")
        start_attempt(tdi)
        tick(18)
        verify(sound._fire_mix>0.01 and sound._fire_mix<.99, "blending")
        tick(18)
        verify(sound._fire_mix==0 and not sound.fire.playing and sound.volume_db==-15.0, "settled")
        verify(is_equal_approx(sound.pitch_scale,m.rpm/1800.0*m.tone),"steady motor pitch")
        sound.stop()
        tick(1)
        verify(sound.playing and not sound.fire.playing and not sound.starter.playing, "resume directly into idle")
        sound.turn_key(false)
        verify(sound.key.playing and not sound.playing and not sound.fire.playing, "off")
        start_attempt(tdi)
        tick(14, .9)
        verify(m.rpm > m.idle + 500 and sound._fire_mix==0.0, "throttle clears catch")
        start_attempt(tdi)
        m._stall()
        tick(1)
        verify(not sound.playing and not sound.fire.playing and not sound.starter.playing, "stall during flare")
        m.reset()
        verify(m.start() and m.key_down() and m.cold_crank, "cold attempt")
        tick(300)
        verify(sound.starter.playing and not sound.playing and not sound.fire.playing and m.state=="cranking", "cold attempt never catches")
        m.key_up()
        sound.stop_crank()
        tick(3)
        verify(not sound.starter.playing and not sound.playing and not sound.fire.playing, "release silences crank")
        verify(m.key_down(), "warm second attempt")
        tick(50)
        sound.stop()
        verify(not sound.starter.playing, "pause")
        tick(1)
        verify(sound.starter.playing and not sound.fire.playing, "resume while cranking")
        m.key_up()
        tick(1)
        verify(not sound.starter.playing and not sound.playing and not sound.fire.playing, "early release")
        m.drown()
        verify(m.key_down(),"drowned attempt")
        tick(150)
        var strong := float(sound.starter.pitch_scale)
        tick(240)
        verify(m.weakness==1.0 and sound.starter.playing and sound.starter.pitch_scale < strong*.5 and sound.starter.volume_db < -18.0, "failed engine slowing")
        verify(not sound.fire.playing and not sound.playing, "failure cannot fire")
        m.key_up()
        tick(1)
        m.key_down()
        tick(60)
        m.key_up()
        tick(1)
        m.key_down()
        tick(5)
        verify(m.blackout and not sound.starter.playing and not sound.playing and not sound.fire.playing, "dead battery")
        sound.stop()
        verify(not sound.key.playing and not sound.click.playing, "stop all")
    print("Starter audio: ",checks," checks, ",bad," failures")
    sound.free()
    await create_timer(.25).timeout
    await process_frame
    quit(1 if bad else 0)
