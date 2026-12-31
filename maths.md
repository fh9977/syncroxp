# The Syncro Experience 1.34 · Vehicle maths

This guide follows a drive from the values typed into the Garage to the time saved at the finish. It also describes how the Simulator measures the same drivetrain under controlled conditions. All coefficients belong to this game. The results describe the simulated van on its virtual surfaces.

[Project and build](readme.md) · [Driver’s manual](user-manual.md)

1. [From garage settings to motion](#from-garage-settings-to-motion)
2. [Engine, controls and transmission](#engine-controls-and-transmission)
3. [Wheel forces and longitudinal integration](#wheel-forces-and-longitudinal-integration)
4. [Engine temperature, fuel and water](#engine-temperature-fuel-and-water)
5. [Terrain and tyre sink](#terrain-and-tyre-sink)
6. [How the suspension changes grip](#how-the-suspension-changes-grip)
7. [Steering and movement across the road](#steering-and-movement-across-the-road)
8. [How Seb estimates the minimum equipment](#how-seb-estimates-the-minimum-equipment)
9. [Training circuit differences](#training-circuit-differences)
10. [Simulator measurements](#simulator-measurements)
11. [Damage calculations](#damage-calculations)
12. [Race timing and recovery](#race-timing-and-recovery)

## From garage settings to motion

A gear sets a **speed ratio**. Torque and grip set separate **force limits**. A van can have enough engine torque to spin a wheel and still lack the traction to move. On broken ground, the calculations run for each tyre, so changing the line by a few centimetres can change which differential lock helps.

The update starts in [cockpit.gd](game/cockpit.gd) and [ride.gd](game/ride.gd). Each driving tick of duration `dt` processes controls and steering, advances [motor.gd](game/motor.gd) using the last contact solution, checks terrain hazards, moves the chassis, solves the new pose and checks damage. This order matters when replaying a sudden impact. A reset samples the first pose immediately.

- Distances are metres, time is seconds, angles are radians, speed `v` is signed m/s, wheel speeds `w[i]` are rad/s, engine speed `n` is rpm. Use `3.6 |v|` for km/h and `C = 30/π` to convert rad/s to rpm. The four indices are front left, front right, rear left and rear right.
- `M` is mass in kg, `L` wheelbase, `b` half track, `H` centre-of-gravity height, `R` rolling radius, `g = 9.80665 m/s²`. Forces are newtons, torques N·m, inertias kg·m². Grade `q = rise/run` is positive uphill in the van's forward direction. A 10% grade gives `q = 0.10` and `atan(q) × 180/π = 5.71°`.
- In the formulas, `clip(x,a,b)` clamps x to [a,b], `sat(x) = clip(x,0,1)`, `mix(a,b,t) = a + (b−a)t`, and `S(a,b,x) = z²(3−2z)` with `z = sat((x−a)/(b−a))`. `toward(x,y,d)` moves at most d towards y without overshoot. `filter(x,y,k,t) = mix(x,y,1−exp(−kt))`. Products use either juxtaposition or `*`. Updates in code blocks run in order.
- The motor subdivides each positive tick into `max(1, ceil(120 dt − 10⁻⁶))` equal slices of duration `d`. Each slice has `max(1, ceil(480 d − 10⁻⁶))` equal contact steps of duration `h`. At 60 ticks/s that means two engine updates, eight contact steps and 32 constraint sweeps per tick.

### Factory settings, gearing and tyre size

[spec.gd](game/spec.gd) supplies the two factory profiles. Both use 1,900 kg, four cylinders, idle 900 rpm, rear fraction 0.54, wheelbase 2.455 m, track 1.570 m, clearance 0.260 m, travel 0.170 m and H = 0.780 m. Both have 100% springs and damping, 2.5 bar AT tyres, standard VC, drag coefficient 0.48 and frontal area 3.2 m².

| Quantity | The O.G. (blue) | Jagdwagen (green) |
| --- | ---: | ---: |
| Engine | 1,896 cc TDI AFN, variable turbo | 1,588 cc TD JX, fixed turbo |
| Peak torque | 235 N·m at 1,900 rpm | 138 N·m at 2,500 rpm |
| Rated power | 80.9 kW at 4,150 rpm | 51 kW at 4,500 rpm |
| Governor | 5,100 rpm | 6,000 rpm |
| R, G, N | −6.03, 6.03, 0 | −6.03, 6.03, 0 |
| 1, 2, 3, 4 | 3.78, 1.88, 1.14, 0.73 | 3.78, 2.06, 1.23, 0.78 |
| Final drive F | 4.86 | 35/6 |
| Tyre | 215/70 R16, 746 rev/mile | 195/80 R16 |
| Rolling radius | 0.343345 m | 0.359200 m |

A direct final drive takes priority over crown teeth divided by pinion teeth. A 746 rev/mile profile with the exact 215/70 R16 AT combination uses the measured rolling circumference `1609.344/746`. Otherwise the radius is rim radius plus sidewall height. Width is entered in mm and aspect in percent.

```text
R = 1609.344/(2π × 746)                              matching KO2
R = 0.0127 rim_inches + 0.001 width × aspect/100    otherwise
D = signed gear ratio × F
gear_rpm(v) = |v D| C/R
speed_kmh(n) = n × 2π R × 0.06 / |D|                in gear, no slip
shaft_rpm = (w[2] + w[3]) D C / 2
power_kW(T,n) = T n π/30000
```

The rear shaft rpm follows actual wheel spin and can differ sharply from `gear_rpm`. [garage_view.gd](game/garage_view.gd) uses fourth at 4,500 rpm for a gearing comparison, or `65 × 746 × D/60` rpm at 65 mph on the matching KO2 gear page. For the blue van, `D = 3.5478` in fourth, giving **2,867 rpm at 65 mph** and **164.2 km/h at 4,500 rpm**. The green van gives **133.9 km/h at 4,500 rpm**. These are gearing calculations. Reaching either road speed depends on available power.

`Spec.validate` applies the per-field ranges and whole-number requirements in `LIMITS` and `INTEGER`. It requires `idle < torque_rpm < power_rpm < redline`, `G ≥ 1st > 2nd > 3rd > 4th`, final drive 2–9 and R between 0.23 and 0.54 m. Both low-curve overrides must be ≤ peak torque. Boost points must be below redline and a specified full-boost point must exceed onset. For peak torque `Tmax`, peak-torque speed `nt`, rated speed `np` and rated kW `P`, the admissible power interval is `[power_kW(Tmax,nt)−0.5, power_kW(Tmax,np)+0.5]`.

### Inertia, tyre factors and losses

In `Motor.configure`, `V = displacement_cc/1588`, `W = width/195` and `p = pressure_bar/2.5`. Petrol includes turbo petrol.

```text
Iw = 1.94 (R/0.3592)² clip(√W,0.85,1.4)                  per wheel
Ie = 0.176 clip(V^0.8 (cylinders/4)^0.15,0.55,3)
     × (0.79 petrol, 1.09 TDI, 1 otherwise)
K = capacity if positive, otherwise 220 Tmax/138           peak clutch torque
A = 0.6125 Cd area                                         drag factor, 0.9408 stock
Pground = clip(√((M/1900) p/W),0.5,1.7)
```

| Tread | Hard road | Mud | Sand | Ballast | Rolling resistance |
| --- | ---: | ---: | ---: | ---: | ---: |
| AT | 1 | 1 | 1 | 1 | 1 |
| Road | 1.06 | 0.63 | 0.72 | 0.83 | 0.78 |
| MT | 0.89 | 1.22 | 0.91 | 1.06 | 1.32 |
| Sand | 0.84 | 0.85 | 1.28 | 0.92 | 1.19 |

Multiply the hard-road column by `clip(1−0.16 |p−1|,0.78,1)` to obtain `roadFactor` and the last column by `p^(−0.42)` to obtain `resistance`. For softness f and sand fraction j the loose-ground multiplier is

```text
terrain(f,j) = mix(ballast, mix(mud,sand,sat(j)), sat(2.5 f+j))
               × clip(1+0.15 (1−p),0.85,1.12)
```

Lower pressure thus changes rolling resistance, grip and how fast the wheel digs into the surface. The model uses the same rolling radius at every pressure for a given tyre specification.

## Engine, controls and transmission

### Full-load torque

`Motor.full_torque` returns zero at or below zero rpm and at or above the governor `ng`. For the exact JX idle, governor, peak speeds and outputs with TD family and both low-curve overrides zero, linearly interpolate adjacent points below. The 4,500 rpm point is defined by power.

```text
rpm      0   500  900  1300  1650  2000  2500  3000  3500  4000
N·m      0    43   82   101   116   129   138   135   129   119

rpm      4500            4650  5200  5700  5950  6000
N·m      51000 C / 4500    99    87    73    64     0
```

Auto family resolves engine names containing TDI or AFN to TDI, otherwise TD. Auto turbo selects variable for TDI, none for NA diesel or petrol, fixed otherwise. For other curves let `ni` be idle and `Tp = 1000 P C/np`. An explicit positive tuning value replaces its default.

- Idle torque point `T0` defaults to `Tmax` times 0.43 for TDI, 0.48 for petrol, 0.59 otherwise.
- Midpoint torque `Tm` defaults to `mix(T0,Tmax,k)` with k = 0.58 variable, 0.70 no turbo, 0.42 fixed.
- Interpolate linearly through `(0,0)`, `(ni,T0)`, `((ni+nt)/2,Tm)`, `(nt,Tmax)`.
- From nt to np, use `mix(Tmax,Tp,((n−nt)/(np−nt))^e)`, e = 1.48 for TDI and 1.18 otherwise.
- Above np, let `z=(n−np)/(ng−np)`. Torque falls to `Tp (1−0.46 z) (1−S(0.92,1,z))`.
- Cap the result at both `Tmax` and `1000 P C/n`. The JX table bypasses this extra cap.

### Input and starting

The accelerator fraction is the touch height above the bottom of the pedal divided by its height, clipped to [0,1]. Values ≤0.04 become zero and values ≥0.98 become one. The brake starts at 0.035. The smallest positive touch pressure so far is the baseline `p0`. Once a sample exceeds it by more than 0.025, the target becomes

```text
rise = sat((pressure−p0) / clip(0.7 p0,0.08,max(0.08,1−p0)))
brake_target = 0.035 + 0.965 rise^1.35
```

Before a pressure change is detected, use `0.035+0.965 S(0.18,1.22,hold_seconds)`. Brake approaches target by up to `6 dt` per tick and releases to zero. The motor clamps throttle and brake B to [0,1]. Its stall checks see this input throttle. Effective throttle `u` equals input throttle times `1−B`. When parked (handbrake set and `|v| < 0.3`) or holding the clutch, u equals input throttle. A stopped engine supplies zero torque.

Ignition selects N. Outside the training stand, the key requires `|v| ≤ 0.14`. Glow lasts 1.8 s. A crank begun during glow stays cold until the key is released. With t seconds since cranking began, the rpm shown is

```text
cold       mix(92,234,min(t,1)) + 13 sin(19 t)
normal     88 + 96 t + 18 sin(t (16+6 t))
failed     mix(90,235,min(t,1)) (1−0.72 S(3,6,t)) + 20 sin(18 t)
```

Only a normal uninterrupted crank transitions to running at idle after 2 s. A failed engine gets two weak attempts before blackout. Outside running or active cranking, residual rpm decays towards zero at 2,600 rpm/s.

The selector in [gate.gd](game/gate.gd) proposes a gear from the drag, with a separate left-then-vertical gate for R and G. The motor makes the final decision for both taps and drags. A new shift is refused while cranking. Entering or leaving R or G requires N in between gears. Selecting R or G requires `|v| ≤ 0.04`. All gears reject `gear_rpm > ng` and reject opposing rotation if `|v| > 0.16`. A VC or lock command waits 0.52 s and a second tap cancels it. Engaging an axle lock also requires left and right wheel speeds to differ by less than 4 rad/s. Releasing a lock and switching the VC do not require synchronisation.

### Boost, idle and engine braking

Automatic boost onset is `min(0.7 ng, ni × (1.12 variable, 1.333333 otherwise))`, also capped at 70% of a supplied full-boost speed. Automatic full boost is `min(ng,max(onset+300,nt × (0.92 variable, 0.82 otherwise)))`. Positive manual values override each respective point.

```text
spool = S(onset,full_boost,n) with turbo, else 0
k = 5.4 if u ≤ 0.4, else 5.8 variable or 3.3 fixed
boost = filter(boost, spool min(1,1.35 u), k, d)
Tavail = full_torque(n) (1−(0.34 TDI, 0.18 otherwise) max(0,spool−boost))
fire = 1−stutter (0.48−0.4 sin(39 phase_seconds))
idleTorque = clip(0.31 (ni−n),0,min(37,0.24 n))
drag = (1.24 petrol, 1.1 TDI, 1 otherwise) (12+0.006 n) sat((n−ni)/420) √V
```

When parked, holding the clutch, in N or G, or within the first 0.1 s of engagement, the engine limits demand to a target speed. In other cases demand equals u.

```text
target = mix(ng × 4850/6000, ng+250, S(0.65,1,u))
limited_demand = u sat((ni+u(target−ni)−n)/250)
loss = (1−demand) drag
```

For G or an assisted clutch bite, with clutch released and van unparked, substitute `clip(0.86 (ni+1230 u−n)+loss, 0, min(21+39 u+loss,Tavail))` for idleTorque. Net crank torque is

```text
T = max(idleTorque, demand Tavail) fire − loss − 0.46 max(0,n−ng)
```

### Clutch and launch

A gear change or clutch transition resets engagement, launch, lugging and crawl timers. A launch starts in 1, R or G below 0.38 m/s in magnitude. A partly or fully depressed pedal in 1 or R enables assisted bite. Pressing the clutch sets pedal depth to 1. Releasing it decreases depth by `d/1.3` to zero. The final capacity is the following branch result multiplied by `bite = S(0.15,1.22,1.3 (1−depth))`.

1. If parked and either u > 0.001 or guided training is active, reset both engagement and launch clocks, re-arm launch for 1/R/G and transmit zero. A held clutch, N or non-running engine also transmits zero.
2. Advance engagement time by d. Write `t = engagement−0.095` and return zero until t is positive. Assisted bite ends and clears launch when depth is zero and shaft rpm exceeds `ni+100`.
3. With tutorial rut load >0.5 use `K min(1,t/0.3)`.
4. In G or assisted bite, `target = ni−48+1230 u`. Use `clip(T+0.62 (n−target),0,K) min(1,t/0.3)`. Replace the clipped term with K when n exceeds target by more than 180 rpm and shaft rpm exceeds target.
5. Ordinary launch uses `target = ni+1160 u`. Increment launch clock a by d for u > 0.01, capping it at 0.38 s when speed magnitude is below 0.1 and either the handbrake is on or B > 0.12. For u ≤ 0.01 reset a below 0.08 m/s. Grace `z = 3.6 S(0.25,1,|v|) u`. End launch if shaft rpm ≥ target−25, shaft rpm >140 with u <0.01, or a >3.1+z. Until then use `min(K, min(1,a/0.3) max(0,T+0.25 (n−target)) + K sat((a−2.15−z)/0.95))`.
6. Normal engagement, including an ended launch, gives `K min(1,t/0.115)`.

### Stall tests inside the engine

Holding raw throttle ≥0.9999 with handbrake set, in gear and clutch released for 0.5 s stalls immediately. Holding the clutch clears both timers and stutter. Parking does the same if raw throttle exceeds 0.001 or guided training is active. For the remaining branches, apply the first matching rule.

| Condition | Timer and stutter |
| --- | --- |
| Tutorial rut load >0.5 in gear | Accumulate lug seconds below 0.72 ni, otherwise reset lug. Stutter = sat(4 lug). |
| G | Accumulate crawl seconds when (speed magnitude <0.3 or n <0.8 ni) and (B >0.04 or handbrake with raw throttle <0.3). Otherwise reset crawl. Stutter = sat((crawl−1.4)/0.6). |
| Other gear, launch and assisted bite finished, engagement >0.3 s | Let z = sat((0.8 ni−n)/(ni × 350/900)). For z >0.02 add d (0.25+0.75 z) to lug, otherwise subtract 3d down to zero. Stutter = min(1,8 lug) √z. |

The engine stalls if crawl exceeds 2 s, lug exceeds 0.56 s or fuel is depleted. These rules explain why braking a moving van in G and holding it still in G can give different outcomes.

## Wheel forces and longitudinal integration

### Load transfer and braking

`Motor._step` calculates limits once per engine slice. Let `a` be the previous filtered acceleration, `U` the supported weight fraction and `l[i]` the relative patch loads from the suspension.

```text
N = M g/√(1+q²)
gravity = N q
rear = clip(rear_percent/100 + (q+a S(1,5,|v|)/g) H/L, 0.15,0.85)
Ni = 0.5 N U l[i] × (rear for rear wheels, 1−rear for fronts)
μi = sat(grip[i])
Fi = Ni μi                                              force limit
shoes = B × (1920 front, 1280 rear) + (2200 per rear if handbrake)
rr = 0.014 resistance + 0.038 max(0,0.85−μi) if μi > 0, otherwise 0
shoeImpulse = h (shoes + Ni R rr + 4.2 rut_load M R)
hold[i] = min(Fi, shoes/R)
```

**Example.** At rest on a 10% grade with either factory chassis, `N ≈ 18,540 N` and the rear axle carries 57.18% of it. On clean asphalt with full contact and AT tyres, the combined rear force limit is about **9,965 N**. Rolling resistance plus grade requires about **2,114 N** before air drag. At peak torque in first with rear drive, ideal wheel force `0.875 Tmax |D|/R` is **11,002 N** for blue and **7,412 N** for green. The first figure exceeds that static rear grip limit. The actual launch also depends on clutch slip, changing loads and turbo response.

### Viscous coupling and tyre contact

Each contact step first transfers an impulse between axles if the viscous coupling (VC) is connected. `kVC` is 0.48 weak, 1 standard or 1.65 aggressive. Initialise impulse and heating sums to zero each engine slice.

```text
δ = (w[2]+w[3]−w[0]−w[1]) F/2
thermal = clip(1+0.003 (Tvc−25),0.8,1.24)
visc = 340 tanh(δ (4.8+0.56 |δ|) thermal kVC / 340)
J = sign(δ) min(|visc h|, |δ| Iw/F²)
dw = J F/(2 Iw)
add dw to both fronts and subtract dw from both rears
sumJ += J
heating += J (δ−dw F)
```

Each tyre retains a longitudinal contact displacement x in metres across steps. The 0.32 m relaxation length, 292,000 N/m stiffness and 1,770 N·s/m damping turn tyre motion into a bounded road force.

```text
net = −gravity − (A+fluid_drag) v |v|
for each wheel i
    belt = w[i] R
    rate = |belt|/0.32
    slip = (belt−v−rate x[i])/(1+h rate)
    x[i] = clip(x[i]+h slip, −Fi/292000, Fi/292000)
    fx = clip(292000 x[i]+1770 slip, −Fi, Fi)
    net += fx
    w[i] -= fx R h/Iw
v = toward(v+net h/M, 0, plough h/M)
crank += T h/Ie
```

The crank starts each slice at `n/C`. For each h clear transmitted impulse j and all brake impulses bi, then run **four sweeps**. Efficiency η is 0.85 with the VC connected, otherwise 0.875. For positive clutch capacity Kb, each sweep does

```text
shaft = (w[2]+w[3]) D/2
Δ = crank−shaft
gain = η if Δ shaft ≥ 0, else 1/η
inverse_inertia = 1/Ie + D² gain/(2 Iw)
dj = clip(j+Δ/inverse_inertia, −Kb h, Kb h)−j
j += dj
crank -= dj/Ie
add dj D gain/(2 Iw) to each rear wheel speed
```

For a non-running engine in gear with positive bite, only the first sweep instead moves the mean rear speed towards zero by at most `40 bite |D| h/(2 Iw)`, applying the same change to both wheels. Each sweep then applies `db = clip(bi−Iw w[i],−shoeImpulse,shoeImpulse)−bi`, increments bi by db and adds `db/Iw` to that wheel. A locked axle replaces its two speeds with their mean. An open axle can thus accelerate one unloaded tyre while a locked axle keeps wheel speeds equal. Accumulating impulses across sweeps prevents fourfold application of the torque limits.

After all h steps, static hold requires handbrake or B >0.03, `Σhold > |gravity|`, `|v| < 0.04` and `|w[2]|+|w[3]| < 0.3`. Set vehicle and wheel speeds to zero and preload `x[i] = gravity hold[i]/(292000 Σhold)`. The final slice updates are

```text
a = filter(a,clip((v−v_before_slice)/d,−9,6),7,d)
Tvc += heating/14500 − (Tvc−25) d/180
fraction = |sumJ|/(340 d)
vc = filter(vc,fraction,12 if fraction > vc else 4,d) if connected, else 0
n = clip(crank C,0,ng) if running
```

VC temperature starts at 25 °C. The VC load `vc` used for steering is a smoothed impulse fraction. The damage calculation uses the temperature itself.

## Engine temperature, fuel and water

`Motor._temperature` runs once per running slice. The race starts at 20 °C with 83% of a 70 L tank. The tutorial circuit starts warm at 80 °C. Race air temperature uses interpolated road elevation Y at station s, `ambient = mix(14,−6,S(Y(1700),Y(4950),Y(s)))`. The default ambient is 14 °C.

```text
warm = min(1, warm+|v| d/1000)                         distance in km, capped at 1
load = max(0,T)/Tmax
flow = S(1,18,|v|)
loadedHeat = filter(loadedHeat,S(0.66,1,load) (1−flow),1/6,d)
```

Above `(4000/4500) np` add 1 °C/s. Otherwise, if coolant is already at least 80 °C, compute a rate in °C/s.

- Start at zero. If `n ≤ (3000/4500) np` and either `n ≥ (1000/4500) np` or u <0.05, set rate to `−0.2 (80−ambient)/66`.
- In gear with clutch released add `0.34 loadedHeat S(0.42,0.88,u) − 0.12 flow (1−load) S(80,85,coolant)`.
- Update to `max(80,coolant+rate d)`.

Clamp all paths between `20+60 warm` and 120 °C. The warning threshold is 100 °C. If both the starting and ending temperature of a slice are 120 °C, accumulate critical time. Below 120 °C, or in guided driving, clear critical time and the oil warning. The oil warning flickers at 10 s, stays on at 15 s and the engine seizes at 20 s. A failure sets the stalled state.

```text
kW = max(0,T) n π/30000
fuel_fraction = max(0, fuel_fraction − (0.72 V+0.27 kW/0.835) d/(3600 × 70))
```

This uses current net torque and updated rpm. The circuit floors the moving exercise's fuel fraction at 0.25. The exhaust effect follows `sat((n−0.72 ng)/(ng × 485/6000))` while running and zero otherwise, filtered at 6/s rising and 1.75/s falling. It has no feedback into torque.

### Water and loss of support

In `Ride.terrain_step`, mean water depth Wd and the maximum excess tyre slip `scuff` come from the contact samples. While running in Wd >0.56 m, accumulate

```text
bow = min(0.27,0.0075 v² + 0.007 scuff)
splash = S(0.91,1.11,Wd+bow)
stranded = S(0.72,0.86,Wd) (1−S(0.3,1.28,|v|))
ingress += dt (1.34 splash + 0.35 stranded)
```

At ingress ≥1 the engine floods. Outside the qualifying condition ingress drains by `2 dt` to a minimum of zero. Both a fast bow wave and lingering in deep water carry risk.

Within 11 m of station 4,750 or 10 m of 3,370, the race checks for a collapsed edge. With heading error e, use `si = s−cos(e) anchor[i].z−sin(e) anchor[i].x`. A tyre is lost when `Y(si)−hub_height[i]+R > 0.78`. Losing two tyres, or one with belly >0.45 and absolute roll slope ≥0.47, triggers 100 front suspension points subject to the damage cap, stops all wheels and applies the handbrake.

The separate `bogged` flag integrates time in [0,1] at +1/s when `|v| < 0.9` and any of scuff >0.72, belly >0.18 or stutter >0.18. Otherwise it decays at 2/s. The flag turns on above 0.36 s. Seb applies stricter tests before giving advice.

## Terrain and tyre sink

[road.gd](game/road.gd) defines the race surface as functions of station s in horizontal metres and lateral offset x, positive to the right. It accumulates unit plan steps `(sin(direction),−cos(direction))` and elevation increments `gradient` at each metre's midpoint. Heading, level Y and centre position interpolate between these samples. `locate` projects the position error onto the road tangent and adds the result to the station guess up to four times, stopping under 0.0003 m and bounding s to [−135, 5265]. Projection onto the final right vector gives x.

The centreline gradient is a terrain input. The motor uses the van's **filtered wheel-to-wheel slope**. For example, the main granite face approaches `0.531+0.069 S(4860,4868,s)+0.008 sin(0.41(s−4861))` before easing towards 0.07 from 4,891 to 4,903 m. The road height function adds the crown, ruts, cross-axle bowls, washouts, shoulders, banks, scarps, granite relief and snow, at the same coordinates queried by the wheels and underside. Between 4,410 and 4,836 m within 4 m of centre, a traversable stone of diameter w and height h contributes `h max(0,1−(1.82 Δs/w)²−(2 Δx/w)²)`. Use the largest overlapping contribution. The large blocking rocks use body collisions instead. For exact piecewise elevations and seeded stone locations see `Road.gradient`, `height`, `_crawl_field` and the relief functions.

### Race contact calculation

`Ride.patch` takes the terrain sample y before sink. All quantities below are **per tyre** unless labelled mean. For the current station use the window `W(a,b,c,d) = S(a,b,s) (1−S(c,d,s))`. Before 3,000 m the surface gives `μ = 0.94 roadFactor`, zero drag and zero sink. From 3,000 m use the following masks.

```text
mud = W(3890,3910,4390,4410)
ballast = W(3500,3530,3730,3770)
broken = S(0.03,0.32,Y(s)−y)
uneven = 0.5+0.5 sin(1.63 x+0.59 s) cos(0.73 x−0.31 s)
fines = 1−S(0.21,0.72,|x−0.82−0.27 sin(0.28 s)|)
slide = sat(3 slide_height(s,x)) within 19 m of 3480, else 0
pit = Road.soft(s,x)
scree = Road.rock_fan(s,x)
```

`pit` tracks the missing edge near 3,370 m and elliptical holes near 4,210 m. The latter use `1−S(0.24,1,min √((Δx/rx)²+(Δs/rs)²))` over `CRATERS` in the allowed strip. The rock fan is centred near 3,810 m. The later Rock Crawl uses surface heights for articulation.

Apply each grip blend in order. The dimensionless local resistance below is called `drag` in the code and contributes to plough force.

```text
μ = mix(0.68,0.81,S(4390,4410,s))
μ = mix(μ,0.51−0.07 uneven−0.31 fines,ballast)
μ = mix(μ,0.59−0.29 broken−0.11 uneven,mud)
μ = mix(μ,0.63−0.49 (1−S(0.32,0.7,|x−0.78−0.16 sin(0.62 s)|)),slide)
μ = mix(μ,0.24,pit)
for 4836 < s < 4918
    granite = mix(0.96,0.659−0.009 uneven,W(4859,4864,4889,4894))
    μ = mix(μ,granite,W(4836,4852,4900,4918))
f = max(pit,0.51 slide,mud (0.34+0.52 broken))
drag = 0.012 ballast + mud (0.023+0.034 broken) + 0.036 slide + 0.055 pit

rubble = S(0.98,1.94,|x|)
μ = mix(μ,0.421−0.082 uneven−0.152 rubble,scree)
drag += scree (0.112+0.124 rubble+0.026 uneven)
f = max(f,scree (0.028+0.24 rubble))

fan = 1−S(9,18,|s−3480+1.07 x|) within 23 m of 3480, else 0
μ = mix(μ,0.416−0.028 uneven,fan)
drag += 0.045 fan + 0.056 (1−S(8,15,|s−4060+x|))
```

For `|x| ≤ 10` and within 15 m of a crossing centre, depth = `max(0,Y(centre)−0.075−Road.height(s,x))`, otherwise zero. At positive depth use wetness `w = S(0,0.18,depth)` and `silt = 1−S(0.34,0.75,|x−0.8−0.19 sin(0.85 s)|)`. These replace softness and drag.

```text
flood at 3225 m
    μ = mix(0.68,0.398−0.028 silt,w)
    f = w (0.36+0.1 silt)
    drag = 0.194 w (1−0.42 S(7,13,|s−3225|))
ford at 4280 m
    μ = mix(μ,0.58−silt (0.31+0.19 S(0.3,0.72,depth)),w)
    f = w (0.21+0.6 silt)
    drag = 0.043 w
```

Above 4,904 m including the short snow approach, the opposite tyre's position influences grip. Here `mudFactor` is the tyre table's mud column.

```text
snow = S(4904,4918,s)
packed(x) = 1−S(0.25,0.53,||x−Road.snow_line(s)|−0.81|)
loose = (1−packed(x)) (1−S(4980,5005,s))
shoulder = packed(x−2 anchor[i].x)
crust = S(−0.42,0.42,sin(2 x+0.19 s+0.2 cos(0.31 s)))
bite = mix(0.045+0.605 crust,0.119,shoulder) √mudFactor
μ = mix(μ,mix(0.344,bite,loose),snow)
f = snow (0.055+0.22 loose)
drag = snow (0.046+loose (0.05−0.044 shoulder))
```

Finally, from 3,000 m onward,

```text
slip = max(0,|w[i] R−v|−0.16)
trench = f Pground (0.022+0.126 S(0,1.5,slip))
dig = 0.8+min(1.45 slip,4) if trench > sink[i], else 0.21+2.8 |v|
sink[i] = filter(sink[i],trench,dig,dt)
grip[i] = μ (1−1.33 sink[i]) × (terrain(f,0) below 4400 m, √roadFactor otherwise)
drag *= mix(1,Pground,sat(f))
```

Use `y−sink[i]` as the new contact height. `scuff` is the largest excess slip sampled. Each tick sums plough resistance and the coefficient of quadratic drag from scratch. With belly support calculated below,

```text
plough = M g (mean(drag + 0.72 sink) + 0.33 belly)
fluid_drag = 166 mean(fan) + 0.5 × 1000 × 0.68 × 1.68 × mean(depth)
```

Plough resistance acts even at very low speeds. Fluid resistance grows with speed squared.

## How the suspension changes grip

[ride.gd](game/ride.gd) estimates pitch, roll and diagonal load in `pose`. [suspension.gd](game/suspension.gd) then resolves tyre support and underside clearance. Travel Tt is split into `bump = Tt × 75/170` and `droop = Tt−bump`. Spring k and damping c are the garage percentages divided by 100.

1. Wheel anchors are `(±b, R−(0.024+clearance−0.26), ±L/2)` in body space, with negative z forward. Sample the floor under each plan location. From 3,000 m in the race and within 85 m of circuit station 392, also sample ±0.18 R/0.3592 m along the van, subtracting 0.048 R/0.3592 m from these two samples. Use the greatest height before applying sink. Define `hi = y−sink[i]+R` with the training adjustments below. Let centre = mean(hi)−R.
2. Calculate cross-axle twist and initial patch loads. At full split, one diagonal pair is unloaded.
3. Filter pitch slope q and transverse slope r at 10/s, jumping straight to target at reset. Integrate the sprung centre independently of the movement of the road bed.

```text
twist = (h0+h3−h1−h2)/4
split = sign(twist) S(0.012,0.5 Tt,|twist| √k)
l = [1+split, 1−split, 1−split, 1+split]
q_target = clip((h0+h1−h2−h3)/(2 L),−0.71,0.71)
r_target = clip((h1+h3−h0−h2)/(4 b),−0.51,0.51)

sprung += bed−previousBed
stiffness = 163 k × 1900/M
bounce = (bounce + dt stiffness (centre−sprung))/(1+dt (19 c+dt stiffness))
sprung = clip(sprung + bounce dt, centre−bump, centre+droop)
```

Reset sets sprung to centre and bounce to zero. The pitch offset filters `0.004 clip((v−v_previous)/max(dt,0.001),−7,5)` at 10/s. Body pitch equals `atan(q)+offset`. Body roll is `atan(r)+clip(0.007 v² tan(steering)/L,−0.05,0.05)`. Body trim height is `0.024+clearance−0.26+0.009 stutter sin(48 phase_seconds)`. The HUD independently filters `100 q` at 6/s and updates the rounded percentage when it differs from the previous integer by at least 0.64 points.

### Bump stops, grounding and wheel lift

Let U and Z be the tilted body's unit up and back vectors and `u = U.y`. Transform each anchor by the body rotation and trim to get its rest vector. Sample the terrain under `rest−R U`. In detailed mode repeat with offsets `a = 0.048 (R/0.3592) U ± 0.18 (R/0.3592) Z`, subtracting `a.y` from each extra height. The highest of these samples gives `target = sample−sink[i]+R u`. Active lesson ruts use the prescribed hi instead.

Set `base = max(sprung, max_i(target[i]−rest[i].y−bump/u))`. If bump stops raised the body, clamp bounce to at least zero. The following **48 underside probes** use `a=L/2`. Each local y coordinate equals 0.236 m plus the tabulated offset. Rotate the probe with the body, then add the body's world position using height `base+trim`.

| Zone | Local x (m) | Local z (m) | Offset (m) |
| --- | --- | --- | ---: |
| Front bumper | 0, ±0.4, ±0.8 | −a−0.92 | 0.190 |
| Rear bumper | 0, ±0.4, ±0.8 | a+0.92 | 0.165 |
| Front differential | 0, ±0.34 | −a | 0.015 |
| Rear differential | 0, ±0.34 | a | 0 |
| Gearbox casing | 0, ±0.34 | 0.55a | 0.036 |
| Oil sump | 0, ±0.34 | a+0.49 | 0.055 |
| Crossmember | 0, ±0.34 | (−0.58, −0.29, 0, 0.26) × a | 0.038 |
| Front arms | ±0.74b | −a | 0.027 |
| Rear arms | ±0.74b | a | 0.018 |
| Left and right sills | ±0.79 | (−0.68, −0.32, 0, 0.32, 0.68) × a | 0.085 |

For travelled plan distance dxy, sample `clip(ceil(dxy/0.19),1,8)` evenly spaced intermediate-to-final poses on the circuit or past 2,996 m, otherwise just the final pose. Interpolate position, right vector and origin height linearly and rotation by spherical interpolation. A reset or jump over 4 m starts a fresh sweep. Each zone keeps the greatest positive `terrain height − probe height` across all its probes and poses for damage. Only final-pose intrusion lifts the body. Let `lift` be the maximum such intrusion, zero if clear.

```text
belly = 0.76 S(0,0.185,lift)
level = base + lift
demand[i] = (target[i]−level−rest[i].y) u
stroke[i] = clip(demand[i],−droop,bump)
air[i] = max(0,stroke[i]−demand[i])
l[i] = 0 if air[i] > 0.0005, else l[i] S(−droop,−0.63 droop,stroke[i])
if Σl > 0.0001 multiply all four loads by min(2,4/Σl)
supported = sat(1−belly−0.18 S(0.22,0.9,mean_water_depth))
```

The motor receives both these relative patch loads and the separate supported fraction. Their product explains why high-centring reduces traction even with both differentials locked. Lifting the body for clearance leaves the spring integrator's `sprung` value unchanged.

## Steering and movement across the road

### From a finger drag to front-wheel angle

`Cockpit.drag` supplies horizontal movement divided by 180 in HUD coordinates, or the signed angular change divided by 2.56 when rotating the rim and both radii exceed 66. `Ride.wheel_drag` adds this delta to the previous input's arc. With `Q = π/(2 × 2.56)`,

```text
arc(r) = r + sign(r) 0.75 max(0,|r|−Q)²
a = arc(previous_input) + delta
e = |a|−Q
input = a if e ≤ 0, else sign(a) min(1,Q+2e/(1+√(1+3e)))
```

The connected VC produces a restoring effect z. When disconnected z = 0.

```text
bite = sat(0.5 supported (grip[0] l[0]+grip[1] l[1]))
z = √(bite kVC) (S(0.02,1.1,|v|)+0.45 S(0.02,0.45,vc))
```

When the driver holds the wheel, the target is `input (1−0.16 z (1−S(0.56,1,|input|)))`. Rack travel time τ in seconds per unit starts at 1, or 1.25 with only the rear locked. With the front locked replace it by

```text
τ = (mix(5,3,S(0.05,1.05,|v|)) + (0.95 if rear locked, else 0))
    × (0.84+0.16 clip((grip[0]+grip[1])/2,0.12,1)+0.12 throttle_effort)
    × mix(1.38,0.85,S(0,0.54,|rack|))
```

In the guided slalom with both locked from 488 m, multiply τ by 1.1 and limit the target to ±0.405. Farther out than Q, steering farther in the same direction multiplies τ by `1+5 (|rack|−Q) S(3,10,|v|)`. A command towards centre divides τ by `1+0.38 z (0.28 if front locked, else 1)`. Move rack towards the target clipped to ±1 by at most `dt/τ`.

On release move rack towards zero at rate `S(0.02,1,|v|) mix(1/2.8,1/0.65,S(2,12,|v|)) (1+0.88 z)`, multiplying by 0.46 with the front locked. The speed gate prevents self-centring at rest.

```text
t = max(0,(|rack|−0.028)/0.972)
precise = t (0.21+t (0.54+0.25 t))
response = sign(rack) mix(precise,t,0.5 (1−S(5,18,|v|)))
rearPath = √((10.9/2−0.0005 width_mm)²−2.455²)−b
mechanical = atan(2.455/rearPath)/(1+0.006 max(0,|v|−2.5)²)
lateral = atan(min(8.3 roadFactor,9.81 b/H) L/max(1,v²))
limit = min(mechanical,lateral)
steering = response × limit
```

The kerb circle uses the original 2.455 m wheelbase for the mechanical stop, even on custom vans. The lateral limit and turn use the configured L. The model limits steering by speed and stability. It has a single longitudinal speed and no independently integrated lateral tyre velocity.

### Optional steering assistance

Let `dir = −1` in reverse motion and +1 otherwise, `look = clip(0.65 |v|,3,19)` and `δ` be the shortest signed angle from current yaw to the road heading at `s+0.4 look dir`. Start offset e at the van's lateral position. Subtract the snow line above 4,904 m or the [hazards.gd](game/hazards.gd) target line at stations 4,680–4,830, 3,325–3,392 and 4,504–4,572. Both targets are evaluated at `s+look dir`. The rock target uses smooth interpolation between `ROCK_LINE` knots. Other hazards use `1.65 side S(−warning_distance,−10,Δs) (1−S(9,22,Δs))` in their approach window.

```text
correction = atan(L (δ dir/look − 0.35 e/look²))
strength = mix(0.9,0.15,S(0.05,0.8,|rack|)) (1−S(0.8,1,|rack|))
within 12 m of station 4634 multiply strength by
    (1−S(0.85,1.65,lateral_position)) (1−S(0.1,0.52,rack))
steering = clip(steering+strength correction,−limit,limit)
```

The displayed front wheels use separate angles `atan(L tan(steering)/(L−anchor[i].x tan(steering)))`. Their rotation accumulates `−w[i] dt` wrapped to ±π.

### Chassis arc, margins and impacts

`Ride.advance_chassis` projects the travelled distance into plan view and follows the rear-axle arc. Let f be the forward unit vector `(sin(yaw),−cos(yaw))`.

```text
distance = v dt/√(1+q²)
turn = distance tan(steering)/L
multiply turn by 0.85 if front locked and by 0.94 if rear locked
f_new = forward(yaw+turn)
a = turn/2
chord = distance sin(a)/a if |a| > 0.00001, else distance
pos_new = pos + rotate(f,a) chord + (f_new−f) L/2
```

Locate the new pose in road coordinates. Race station is bounded to [−12, 5019.8]. The lateral margin is `max(0.15,road.width(s)−max(0.92,b+0.0005 width_mm))`. On the right in the viewing bay, blend this margin towards 11 m by `W(4624,4628,4640,4644)`. Limit the offset to ±margin. Let e be the signed heading error relative to the local road tangent.

- Solid block collisions cancel the move, set collision speed to signed v, clear v and all wheel speeds and set the impact timer to 1.5 s. The body rectangle has fixed half dimensions 2.29 × 0.93 m. The tree at 3,090 and rock at 4,550 are rectangles with half length 1.46 m and lateral interval from −4.55 to −0.20 or −0.45 m. Within 4 m of their station the separating-axis test checks both road axes and both vehicle axes. The parked van near the far end uses the same test in its own frame.
- For the boulders in `Hazards.BLOCK_GROUPS` from 4,680 to 4,830 m, groups qualify within 6 m of the lead rock. Rotate the rock's centre offset by −e into vehicle coordinates `(a,b)`. A hit requires `max(0,|a|−2.29)² + max(0,|b|−0.93)² < (0.49 diameter)²`.
- The bay wall checks six points at each side of the front, middle and rear. For points beyond x = 3.3, rotate `(s−4631,x−3)` to `(u,v)=(0.8 Δs+0.6 Δx,−0.6 Δs+0.8 Δx)`. A hit requires u ≥8.4 or `|v| > 1.7+0.53 (1−S(0,4,u))`. The bay test applies for 4623 < s < 4645 and van x >0.8.
- Beyond a road margin, when `e sign(x) distance > 0`, the first rail impact records `v |sin(e)|` and multiplies v by `max(0,cos(e)−0.16 |sin(e)|)`. Continuing contact multiplies v by `exp(−0.3 |distance| |sin(e)|)` instead. Moving 0.08 m inside the margin clears contact.
- With assistance or rail contact, heading outward moves e towards zero by up to `0.53 |distance| S(margin−0.65,margin,|x|)`. Clipping station stops the vehicle and wheels. Clipping position projects it back to the road. Crossing a lateral margin sets a 0.45 s blocked timer and multiplies remaining outward error by 0.68. Final yaw equals the tangent plus e clipped to ±1.13.

## How Seb estimates the minimum equipment

[race_guide.gd](game/race_guide.gd) uses a static breakaway estimate. It runs only with assistance during race or stage practice. The van must have a running engine in gear, throttle ≥0.15, brake ≤0.01, handbrake off, clutch released, pedal depth ≤0.20, no shift drag or pending control, no active collision, rail or block, and `|v| ≤ 0.5`. A driven tyre must have directional slip `dir (w[i] R−v) > 0.72`, with dir = −1 in R. The same attempt must stay within 0.11 m of its anchor for 0.9 s.

Use the load equations with zero acceleration and the same rr. The advice estimator accounts for rolling resistance on both sides of the comparison.

```text
required = plough + dir N q + Σ(Ni rr[i])
limit[i] = Ni (μi+rr[i])
axle = 2 min(left,right) open, left+right locked       using the two limits
traction = rear_axle + (min(front_axle,340 F/R) if VC connected, else 0)
pedal = current effort if G available, else max(0.78,current effort)
Tlaunch = min(K,pedal full_torque(ni+1160 pedal))
drive = Tlaunch × F × η × |candidate_gear_ratio|/R
```

Candidates add the fewest controls first in `OPTIONS` order, leaving existing equipment engaged. A new front lock requires front drive. G is excluded in reverse or water deeper than 0.03 m, or if the current ratio already supplies enough force for the candidate drivetrain. Require traction and drive each to meet the required force. A VC or lock change must improve traction by over 1 N. The first qualifying change wins. A spinning axle with ≥4 rad/s left-right difference adds a braking prompt for lock engagement.

If nothing qualifies after 2.1 s, G with VC and rear lock, water ≤0.01, grade in [0,0.30), maximum sink >0.075 and effort ≥0.45 can trigger a reverse-out suggestion. A move over 0.26 m clears active equipment advice. Moving over 1 m clears the duplicate-attempt suppression. Advice never changes forces.

## Training circuit differences

The circuit wraps at 700 m. [werk_road.gd](game/werk_road.gd) and [werk_guide.gd](game/werk_guide.gd) supply lesson-specific inputs. The static briefing runs the motor on a stand at zero grade without advancing the chassis. The practical lesson uses the normal drivetrain with the following adjustments.

### Circuit profile and contact

Let `t = s mod 700`, `span(a,b,r) = S(a−r,a+r,t) (1−S(b−r,b+r,t))`. Each softened rise from a to b at grade q with transition radius r is `q [T(t−a,r)−T(t−b,r)]`, where `T(z,r)=(z+r)²/(4r)` for `|z| < r`, otherwise `max(0,z)`. The bed sums these rises (a, b, q, r).

```text
(350,367, 0.270,2.0)    (368,379,−0.222,2.0)    (384,405,0.031,1.6)
(413,435, 0.202,1.6)    (449,472, 0.533,2.5)    (468,565,0.012,1.8)
```

The bed starts flat and returns from the sum of all rises over 572–694 m using r = 4. The height sampler adds ruts and alternating cross slopes before the suspension calculation. Before 309 m and from 606 m, raw grip is 0.94 and drag is zero. Within the loose section use these coefficients.

```text
side = S(−0.18,0.18,x)
mud = span(315,341,3) before 344, span(348,368,2) from 344 to 380,
      (1−side) span(384,405,1.7) + side span(413,435,1.7) from 380 to 438
dry = 0.79−0.047 sin(1.05 t+0.94 x)
wet = 0.202+0.005 sin(1.24 t+2 x) before 344, 0.64 until 380, then 0.068
raw = mix(dry,wet,mud)
drag = 0.015 span(311,562,2) plus one of
    t < 345      0.076 span(315,338,2)
    t < 380      0.048 span(350,367,1.65)
    t < 409      0.057 span(384,405,1.6)+0.102 mud
    t < 438      0.026 span(413,435,1.6)+0.047 mud
```

From 438 to 606 m replace grip and drag with

```text
ramp = 0.67 + (2 S(−0.45,0.45,x)−1) 0.304 tanh(3 sin(1.25(t−449)+1.04))
raw = mix(0.785−0.03 sin(1.07 t+0.94 x),ramp,span(447,473,2.5))
raw = mix(raw,0.52+0.017 sin(0.65 t+x),S(481,488,t))
raw = mix(raw,0.94,S(604,606,t))
drag = mix(0.015+0.059 span(448,472,2.3),0.049,S(481,488,t)) (1−S(604,606,t))
```

Apply the lesson's sink and tread model to every circuit tyre.

```text
f = sat(drag/0.136)
sand = S(481,488,t) (1−S(604,606,t))
rut = f Pground (0.012+0.043 S(0.3,2.5,slip))
sink[i] = filter(sink[i],rut,4,dt)
grip[i] = raw mix(roadFactor,terrain(f,sand),S(0,0.025,drag)) (1−sink[i])
drag *= mix(1,Pground,f)
fluid_drag = mean(192 span(315,338,2) + 315 span(347,365,2)
                  + 174 span(384,405,2) + 276 span(413,435,2) + 258 span(442,470,3))
```

Here slip uses the same 0.16 m/s deduction as race sink. Plough force uses the normal formula. The training circuit uses the spray coefficient in place of race water or slide drag.

### Guided stalls, ruts and heat

- The four guided obstacles occupy [310,345), [346,379), [380,409) and [409,438) m. A running forward gear with clutch released, handbrake off and B <0.06 counts as feeding the drivetrain. A trap requires feeding within an obstacle, effort >0.13, plough >500 N and speed magnitude below a threshold. The threshold is `0.12+0.3 S(1.3,3.8,scuff)` or 0.42 once rut load exceeds 0.03.
- A trap builds jam time at 1 s/s if scuff >1, rut load >0.02, or the same gear has lasted >2.2 s with speed magnitude <0.035 and filtered acceleration <0.05. Otherwise jam time decays at 3 s/s down to zero. `rut_load = S(0.45,1.3,jam_time)` while feeding, otherwise zero. This adds resistance to every wheel and changes clutch/stall behaviour as above.
- A non-running engine within an obstacle or after 438 m gets zero throttle and 0.98 brake. Handbrake at speed magnitude <0.2 also sets B = 0.98. Otherwise from 310 to 438 m with VC and handbrake off, cap throttle at 0.79. In an obstacle below 0.22 m/s, N or G/1 with throttle below 0.1 gets zero throttle and 0.98 brake. For a low-rev stop, the lesson temporarily depresses the clutch in gear if handbrake and clutch are released, `min(n,gear_rpm) < 1.15 ni`, B >0.04 and throttle <0.05.
- Stalling on either of the final two obstacles can open ruts at the front-left and rear-right stations. Set `extension = min(R/4,droop/2)`. Single-wheel rut depths are (0, extension+2R/3), diagonal depths (extension+R/2, extension+R/2). With y measured laterally outwards from the tyre line and Δs along the road from the rut centre, rut weight is `S(0,1,age/0.38) (1−S(0.52,1.12,|Δs|)) S(−0.59,−0.32,y) (1−S(0.41,1.04,y))`. Subtract depth × weight from terrain until clearing the ruts beyond 32 m.
- For those two wheels the prescribed gaps are (−R/2, 2R/3) for single and (R/2, R/2) for diagonal. A positive gap raises the sampled floor to at least terrain + gap × weight and multiplies its initial patch load by `1−weight`. A negative gap blends the floor towards terrain + gap by weight. Each opposite wheel gets `2−adjusted_load` on its axle. Blend its grip towards `0.72 roadFactor` by the positive-gap weight before the normal stroke correction.
- Before 300 m, in gears 1–3 with the handbrake released, the next shift prompt requires n ≥2,500 rpm and road-matched rpm >2,125. The lesson can pause motion at the requested shift and at the front and rear unlocking prompts from 553 and 590 m respectively.
- Until the heat demonstration, multiply each positive coolant increment by `0.0125 max(0,100−previous_temperature)`. Between 409 and 488 m while driving forward in G with VC, both locks and both handbrake and clutch released, record initial temperature and starting station capped at 438. Raise the temperature floor linearly from this initial value to 100 °C at 449 m. After triggering the warning add 0.96 °C/s for up to one second while running, capped at 120 °C. Guided driving suppresses the critical heat timer.

## Simulator measurements

[simulator.gd](game/simulator.gd) copies the selected specification into the rolling road. **Power Curve** is calculated immediately. **Run Tests** executes five measurements in order, each with an independent starting state. The Simulator saves completed tests under one run number and retains up to 18 results per test. A stopped run can contain a subset.

Each measurement calls [motor.gd](game/motor.gd) at `dt = 1/60 s`. All four rollers use `μ = 0.94 roadFactor`, full contact, equal left and right support and open differential locks. The motor still calculates axle load transfer, tyre slip, clutch and VC behaviour. The rig bypasses terrain, suspension strikes and race wear. Trials start with the engine running and warm. Flat and moving hill trials restore coolant to 80 °C before each tick. Hill starts begin at 80 °C and allow temperature to evolve.

Playback changes how many fixed ticks the game processes per frame. For playback factor `p`, add `min(frame_seconds, 0.15) p` to the accumulator, run up to `min(9p, floor(60 accumulator))` ticks and subtract their simulated duration. At base 4× or 8× the hill test doubles the factor for launches and quadruples it after 180 ticks of a moving trial. The 1.25 s pause between tests adds no measured time.

### Power curve and chart readings

For indices `j = 0…110`, the power tab uses 111 evenly spaced engine speeds from idle to the governor.

```text
n[j] = ni + (ng−ni) j/110                  rpm
T[j] = full_torque(n[j])                  N·m
P[j] = T[j] n[j] π/30000                  kW
```

For example, 235 N·m at 1,900 rpm gives 46.76 kW. Peak markers and summary values come from the specification. The sampling grid can miss the exact peak rpm. Comparison curves use the saved engine settings.

[dyno_panel.gd](game/dyno_panel.gd) uses rpm as x for power and seconds for the other tests. The cursor converts horizontal position to `x = axis_max × (touch_x−plot_left)/plot_width`, clamped to the combined data span. Within each trace it finds the two neighbouring samples by binary search and returns `mix(y₀,y₁,(x−x₀)/(x₁−x₀))`. An exact sample returns its stored value. Empty series or points outside that series show a dash. The timer and measured thresholds use physics ticks even when plotted points are farther apart.

### Level road and automatic gear selection

[dyno_run.gd](game/dyno_run.gd) runs on level rollers with VC disconnected, handbrake released and brake input zero. The standing tests start in first at idle with full throttle. The automatic driver begins considering upshifts once launch has ended, clutch engagement time is at least 0.45 s and the current road speed corresponds to at least peak torque rpm in that gear.

For each gear `j`, let `D[j]` be its ratio times the final drive. The driver estimates available force at the current road speed.

```text
n[j] = |v D[j]| C/R
force[j] = 0                                      if n[j] < 0.9 ni or n[j] ≥ ng
force[j] = 0.875 min(K,full_torque(n[j])) D[j]/R  otherwise
rr = 0.014 resistance + 0.038 max(0,0.85−μ)
road_load = M g rr + A v²
```

Scan all higher gears in order. Select a candidate only when its force exceeds both the road load and the best force so far, beginning with the current gear. This permits skipping a gear or holding third if fourth would lose pulling power. On a shift, the driver cuts throttle, selects neutral for 14 ticks (0.233 s), engages the selected gear and restores full throttle. The motor solver supplies the actual acceleration.

### Timed crossings and stopping conditions

Let `k` count completed ticks, `v₀` and `v₁` be the speeds before and after tick k, and `x₀` the distance before it. A whole tick advances distance by `Δx = (v₀+v₁) dt/2`. Road speed is `3.6 v` km/h. Wheelspin does not advance the distance counter directly.

- **0–100 km/h.** Record each first upward crossing of 30, 50, 80 and 100 km/h in one launch. For target `V` in m/s satisfying `v₀ < V ≤ v₁`, take `f = (V−v₀)/(v₁−v₀)`. The time from rest is `(k−1+f) dt`. Stop at 100 km/h. Unreached targets retain −1 internally and display a dash.
- **¼ mile.** Start another launch. For the tick crossing 402.336 m, set `d = 402.336−x₀`. Assuming constant acceleration during that tick, compute `v_finish = √max(0,v₀² + 2(v₁−v₀)d/dt)` and `f = 2d/((v₀+v_finish)dt)`. Record the interpolated time, instantaneous finish speed, gear and rpm.
- **Rolling.** Run 40–80 and 60–100 km/h in third, then both ranges in fourth. Each pull starts with a fresh clock, `w[i] = v/R`, engine and shaft at the chosen gear’s road rpm, and clutch engagement time 1 s. Skip a pull starting below `0.8 ni` or at or above `ng`. Keep the gear fixed and use the speed crossing formula above. Successful pulls keep their times independently.
- **Top speed.** Once per second compare speed to its value one second earlier. Require three consecutive changes smaller than 0.004 m/s in absolute value, in gear. Engaging a new gear clears the count. Accept the speed if the engine is running and `v > 0.5 m/s`.

At a finish inside a tick, clamp f to [0,1], interpolate rpm with `mix(n₀,n₁,f)` and integrate the partial distance with `(v₀+v_finish) f dt/2`. Road traces store time, km/h, gear and pull index at the start, every six ticks and at the endpoint. An endpoint within 0.1 s of the previous sample replaces it, allowing a 0.000001 s tolerance.

An engine stop ends a test or pull. Time limits are 90 s for acceleration or each rolling pull, 120 s for the quarter mile and 240 s for top speed. The progress check updates its reference only when speed exceeds the previous reference by more than 0.025 m/s. More than six seconds without such a gain ends acceleration and rolling trials. This also ends quarter-mile or top-speed trials if speed is below 0.5 m/s.

The **Top Speed** limit label uses the first matching row. A failed test can still report a cause even though the speed readout is blank.

| Limit | Condition |
| --- | --- |
| Stalled | Engine no longer running |
| Grip limited | `R max(w)−v > max(1,0.08 v)` m/s |
| Clutch limited | `n−shaft_rpm > 150` rpm and `K < Tmax` |
| No steady speed | Test ended without meeting the steady-speed criterion |
| Rev limited | `n ≥ 0.97 ng` |
| Power limited | Remaining steady runs. The model attributes the limit to road load balancing available power. |

### Hill start from rest

[dyno_hill.gd](game/dyno_hill.gd) connects the VC and tests fixed whole-percent grades `p`, with `q = p/100` and `angle = atan(q) × 180/π`. For example, 38% is 20.8°. Both hill phases reset the motor between grades. Each trial accumulates `distance += v_after dt`.

Test first gear and G separately. Start at `clip(ceil(100 μ),0,100)` percent and descend one percentage point after each failed attempt. The descending search allows for isolated successful launches caused by clutch engagement. Hold 84% throttle against the handbrake, then release it and use full throttle before the motor step on tick 30.

- Fail early if the engine stops, net distance falls below −0.45 m or speed falls below −1.2 m/s.
- Store the speed at tick 210 (3.5 s). At tick 270 (4.5 s), require distance ≥2.5 m, speed >0.65 m/s and a speed loss of at most 0.07 m/s since tick 210.
- Keep the first success per gear, including rpm samples every three ticks starting at zero. A failed 0% trial gives **No start**. The overall best uses the higher successful grade and favours first in a tie.

### Road stall while moving

For each of G and 1–4, start at `v_start = nt R/(C D)` with wheel speeds `v_start/R`, engine at peak torque rpm, full boost, launch disabled, clutch time 1.5 s and full throttle. The rollers let the van accelerate or decelerate freely at each fixed grade.

**Starting estimate.** Use `μ = sat(0.94 roadFactor)` and the rolling coefficient above. The static estimate includes the VC torque ceiling of 340 N·m.

```text
drive = 0.85 min(K,full_torque(nt)) D/R
N = M g/√(1+q²)
rear = clip(rear_percent/100 + q H/L,0.15,0.85)
grip_limit = N μ rear + min(N μ (1−rear),340 F/R)
feasible if N q + A v_start² ≤ min(drive−N rr, grip_limit)
```

If zero grade fails that estimate, begin at 0%. Otherwise bisect [0,1] thirteen times, keeping the feasible end `a` as the lower bound. Begin the motor trials at `min(100,floor(100 a)+1)` percent.

**Measured boundary.** A passing trial sets the lower bound and a failure the upper bound. Until both exist, step from the known bound towards the other by 1, 2, 4, … percentage points, clamped to 0–100%. Then test the rounded-down midpoint until the bounds are adjacent. Report the **first failing grade** and its cause. A failure at 0% is the lower endpoint. Passing 100% reports **No stall** at the rig ceiling. This search assumes one transition between passing and failing loads.

During a trial, evaluate these outcomes in order. Each timed condition counts consecutive ticks and resets when its inequality is false.

| Outcome | Criterion |
| --- | --- |
| Stall | Motor state stalled, no failure flag, fuel remaining |
| Cut-out | Any other non-running engine state |
| Wheelspin | `R max(w)−v > 1 m/s` for at least 60 ticks and the load check below holds |
| Clutch slip | `n−shaft_rpm > 250 rpm` for at least 60 ticks and the load check holds |
| Rollback | `v < −0.02 m/s` for at least 90 ticks |
| Pass | At a whole second from 4 s onwards, `v−v_one_second_ago ≥ −0.0005 m/s`, `n > ni` and `v > 0.35 m/s`. Also pass at 180 s if no failure occurred. |

The wheelspin and clutch slip decisions require `n ≥ 0.8 ni`, `v < v_start−0.04 m/s` and filtered acceleration below 0.005 m/s² at the decision tick. RPM samples are 15 ticks apart, plus the exact final tick. Only an actual stall earns a red ×.

### Factory checks for v1.34

These are simulated readings on the standard rollers, rounded for comparison. The launch row reports **success**. The moving rows report **failure**.

| Measurement | The O.G. | Jagdwagen |
| --- | ---: | ---: |
| From rest to 30 / 50 / 80 / 100 km/h (s) | 2.12 / 4.80 / 11.03 / 17.10 | 3.23 / 7.04 / 17.28 / 31.59 |
| ¼ mile elapsed time and finish speed | 20.42 s at 106.90 km/h | 23.83 s at 91.53 km/h |
| 40–80 km/h in third / fourth (s) | 8.66 / 17.75 | 13.29 / 25.66 |
| 60–100 km/h in third / fourth (s) | 10.74 / 16.88 | 21.76 / 30.50 |
| Sustained top speed in fourth, power limited | 142.54 km/h | 119.69 km/h |
| Best start in first / G | 38% / 86% | 38% / 68% |
| First moving limit in G | 94% wheelspin | 77% clutch slip |
| Stall in first / second / third / fourth | 68% / 28% / 16% / 8% | 41% / 20% / 11% / 6% |

For example, the blue TDI begins the fourth-gear climb at about 69.32 km/h. It stalls at 8% after about 116.8 s. A brief 8% ramp can be crossed on momentum. The sustained test explains why the same gear loses speed on a much longer climb.

## Damage calculations

[damage.gd](game/damage.gd) tracks **eight independent floating-point percentages** for the engine, gearbox, front differential, rear differential, viscous coupling, front suspension, rear suspension and underbody. All losses below are percentage points. They are gameplay calibration values, not predicted repair costs. The stock engine and traction calculations do not multiply torque by a generic health percentage. At the failure threshold the race stops the drivetrain.

### Order, limits and failure

Once per outer driving tick, [ride.gd](game/ride.gd) calls `track_condition` after solving the chassis. A road collapse can charge the front suspension earlier, in `terrain_step`. The ordinary damage update skips a nonpositive timestep or an already failed vehicle. A stopped engine flagged for overheat or water ingestion first requests 100 points on the engine and ends the update. Otherwise the order is heat, engine, shift, axle shocks, lock strain, collision, compression and clearance strikes. After evaluation it stores the current gear, clutch, rpm, speed and wheel speeds for the next tick.

Let `A[i]` be current wear and `W = sum(A)`. For each positive request `p`, while there is no failure, apply

```text
space = 100 − A[i]       Easy
space = 100 − W          Hard
added = min(p, max(0, space))
A[i]  = min(100, A[i] + added)
```

The part that reaches 100, or takes the Hard sum to at least 99.999999, is marked fatal. Subsequent requests have no effect. This makes the order significant for a multi-part hit. Switching to Hard with an already excessive total marks the worst component fatal immediately. Changing back does not clear a failure already latched. In a race, a mechanical failure stalls the engine, zeroes rpm, stops the wheels and cancels a simultaneous finish. The clock continues while waiting for recovery. An ordinary low-rpm stall alone incurs no damage charge.

### Engine and viscous coupling

The VC can take damage even with the engine stopped. These terms use seconds and °C.

```text
hot = clip((VC_temperature − 95)/50, 0, 2)
VC loss = 1.3 dt hot²
high = max(0, (rpm − rated_rpm)/(governor − rated_rpm))
heat = max(0, (coolant − 100)/20)
engine loss from revs    = min(99.9 − A[engine], 1.1 dt high²)
engine loss from coolant = min(99.9 − A[engine], 0.6 dt heat²)
```

Evaluate the engine terms sequentially with the updated value, only while running without failure and outside guided training. Each term stops adding at 99.9 on the engine, although either can trigger Hard's combined limit. For example, at 120 °C VC temperature, the VC accumulates `1.3 × 0.5² = 0.325` points/s. For the actual engine cut-out, water and collapse triggers see [engine temperature, fuel and water](#engine-temperature-fuel-and-water).

### Gear engagement and sudden grip

The shift and shock checks require one stored frame, a running engine without failure, the clutch pedal released and a non-neutral gear. A new gear or releasing a previously depressed clutch tests for either of two conditions.

- Road-matched target rpm exceeds `rated_rpm × 4300/4500`.
- A high-rev hill start meets **all** of `|v| < 1 m/s`, `|q| > 0.08`, previous rpm above `rated_rpm × 3500/4500` and gas above 0.75.

For either, with engine inertia `Ie` and rpm conversion `C = 30/π`, the gearbox receives

```text
mismatch = (target_rpm − previous_rpm)/C
work = 0.5 Ie max(0, mismatch² − (1800/C)²)
gearbox loss = work/1050
```

That leaves a free mismatch allowance of 1,800 rpm. Sudden grip requires gas ≥0.35, brake ≤0.05, handbrake released and no active impact. Skip the front axle when decoupled. Each axle has its own 0.45 s cooldown after a qualifying shock. For each wheel compare absolute slip in rad/s at successive ticks.

```text
before = |previous_spin − previous_speed/R|
now    = |spin − v/R|
```

Only when `before > 20`, `(before−now)/dt > 220` and grip >0.35, add `0.5 Iw (before²−now²)` to that axle's work. Positive axle work costs the corresponding differential `work/480` and the gearbox `work/995`. Both axles can charge the gearbox on one tick.

### Locked turns

For each locked axle use that axle's weaker grip and weaker patch load. Steering angle δ is the road-wheel angle in radians, `b` is half track, and `L` is wheelbase.

```text
strain = max(0, |tan(δ)| 2b/L − 0.018)
load   = supported × min(left_patch_load, right_patch_load)
stress = |v| dt strain S(0.54,0.94,min(left_grip,right_grip)) load
stress = 1.16 stress                         if both locked
front differential loss = 2.2 stress         if front locked
rear differential loss  = 1.8 stress         if rear locked
```

Stress goes to zero at rest, at very small steering angles or when the weaker tyre's grip is ≤0.54. A scrub sound can trigger above `0.2 dt` stress.

### Collision, compression and underbody

A signed collision closing speed `c` with `|c| > 0.35 m/s` costs `0.5 M (c²−0.35²)/760` points. Positive values hit the front suspension and negative values hit the rear. A 1,900 kg van closing at 2 m/s takes **4.846875 points**. A glancing impact uses the normal component of velocity.

For each wheel with a prior sample, let `y` be stroke, `T` total suspension travel in metres, and `r` rear weight fraction. The filter time constant is 35 ms. Only an increase in strike energy counts.

```text
share   = (1−r)/0.46 at the front, r/0.54 at the rear
rate    = (y − previous_y)/dt
smooth  = mix(previous_smooth, rate, 1−exp(−dt/0.035))
limit   = 0.82 sqrt(T/0.17)
energy  = 0.5 × 320 × share × (M/1900) × max(0, max(0,smooth)² − limit²)
damping = mix(1, 0.6, S(0.001,0.02,sink))
impulse = max(0, energy−previous_energy) damping
axle suspension loss = (left_impulse + right_impulse) S(2.1,5.25,|v|)/95
```

This term is zero at speeds ≤2.1 m/s and at full strength from 5.25 m/s. The code saves the present energy even as the wheel unloads. Soft ground attenuates the strike by up to 40%.

[The 48 chassis probes](#how-the-suspension-changes-grip) feed eleven zones. Skip the entire scrape calculation when there is no contact or actual displacement `dxy < 0.00001 m`. In each zone with positive penetration `z`, compute

```text
pressure = min(1, z/0.12)
scrape   = dxy (0.23 + 3.6 pressure)
strike   = max(0, z−previous_depth) (2 + min(155,1.9 v²))
points   = (scrape + strike) × (1.32 for the sump, 1 otherwise)
```

Only the largest zone loss per component is charged each tick. Both bumpers, the crossmember and both sills share the underbody component. Differential housings and control arms hit their respective differential and suspension. The casing hits the gearbox and the sump hits the engine. A loss above 0.6 selects the thump cue, otherwise the scrape cue. Ordinary damage cues have a 1.4 s cooldown. A failure overrides them.

### Reading damage on screen

- Condition boundaries are Good below 1 point, Minor from 1, Moderate from 25, Worn from 50, Severe from 75, Critical from 90 and Failed at 100. Crossing 25, 50, 75 or 90 sets internal advice with a 4 s cooldown, bypassed at 75 and 90. [Seb's race messages](game/race_guide.gd) separately track first crossings of **50 and 90**, critical oil pressure and failure.
- The game tallies each cause's actual added points per component since recovery. The leading cumulative cause wins ties in favour of the most recent. The flying caption uses the latest cause. It shows the difference of the floors of the two component values, or `<1%` on a small first hit. Hits on one part merge during the first 0.53 s. Separate notices can be staggered by 1 s and land at 1.38 s.
- The HUD uses landed values during the animation and live values in the paused report. It floors the maximum on Easy or the sum plus a small rounding tolerance on Hard. Positive wear below one point displays as `<1%`. Neither the animation nor the integer labels delay the physics.
- [report.gd](game/report.gd) distinguishes current wear from the largest value ever reached on each part in that run. Each peak retains its recorded cause across repairs. Peak values can come from different moments, so summing them does not produce the time penalty. Top speed is the largest recorded `3.6 |v|`, rounded for display. Peak coolant reads Hot from 100 °C and Critical from 120 °C.

## Race timing and recovery

[ride.gd](game/ride.gd) accumulates absolute travel. The clock starts on the tick that takes it past 0.1 m. Reverse motion counts. For a finish crossed between stations `s0` and `s1`, add only `dt (finish−s0)/(s1−s0)`, then clamp position to the finish. A split at gate `x` uses `elapsed − dt (1−(x−s0)/(s1−s0))` on its first forward crossing. Full race timing ends at **4,920 m**, before the parking sequence. Village Run ends at 300 m.

For `N` recoveries, let `repaired` accumulate exact wear removed by repairs and `W` be current wear.

```text
incurred = floor(repaired + W + 0.000001)
damage_seconds = incurred on Hard outside the tutorial circuit, 0 otherwise
penalty = 60 N + damage_seconds
result = driving_seconds + penalty
```

`score_damage` adds only the change in damage seconds since its previous call. For example, a Hard run with 327.42 driving seconds, one recovery after 100 points and 7.8 further points records **494.42 s**. With the same driving time and recovery count, Easy records **387.42 s**. Two 0.55-point hits on opposite sides of a recovery still cost one damage second on Hard. Switching mode mid-run recalculates damage seconds and adjusts each recorded split by the incurred whole points at that split. Recovery seconds remain.

### Choosing the recovery point

The latest safe position advances only on a new high station, outside the exclusion distances of 13, 14 and 13 m around 4,750, 3,370 and 3,810 m respectively. Water and belly must each be below 0.02, the van cannot be bogged, and absolute grade must be below 0.23. [Ride.recovery](game/ride.gd) then applies these rules in order.

1. Take the smaller of that safe station and current station minus 8 m.
2. For any [pit](game/road.gd) at `s` with the target in `[s−8,s+22)`, move to `s−8`. Move targets in `[2208,2288)` to 2,204 m.
3. Within 24 m of the flood, slide or ford, return to 24 m before its centre. Move targets in `[4840,4904)` to 4,834 m for the granite approach.
4. [Hazards.safe](game/hazards.gd) moves targets strictly between 13 m before and 6 m after a grouped obstruction back to 13 m before it. For individual obstacles, retreat to 19 m before if inside the open interval from 19 m before to 5 m after, extended to 15 m after for collapse hazards. Never retreat behind the original start.

Recovery clears current wear, retains peak records and fuel, caps coolant at 80 °C, resets VC temperature to 25 °C and sets warm-up distance to 1 km after heat failure, otherwise preserving it. The clock resumes immediately. Restart clears accumulated penalties and peaks.

[RaceBook](game/race_book.gd) records a gate only when a run finishes and its positive finite time is strictly faster than that gate's previous best. Keys separate difficulty, race versus practice, and practice start and finish. All vans compete on a given board. Records retain the van name at finish. The clock displays minutes, seconds and hundredths from `int(100 × seconds)`, truncating, while comparisons use unrounded values.
