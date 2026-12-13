"""Compose 'Tidal Memory', four synchronised 96-second loops. Requires NumPy and ffmpeg."""
import subprocess
from pathlib import Path
import numpy as np

SR = 32000
N = SR * 96
BEAT = .75
ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT/'assets/music'
OUT.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(197603)
TAU = 2*np.pi
# D minor, suspended seconds, open fifths. Eight bars per phrase.
CHORDS = [
    (38,45,53,60,64),(36,43,52,55,62),(34,41,50,57,60),(29,36,48,55,57),
    (31,38,46,53,57),(33,40,48,55,62),(34,41,48,53,62),(36,43,50,55,64),
    (38,45,52,57,65),(41,48,57,60,67),(36,43,52,55,62),(34,41,50,57,65),
    (31,38,46,53,62),(29,36,45,52,60),(33,40,50,55,62),(33,40,49,55,64),
    (26,38,53,57,64),(29,36,48,55,57),(34,41,53,60,62),(36,43,50,55,64),
    (38,45,53,60,65),(36,43,52,55,62),(31,38,46,53,57),(34,41,50,53,60),
    (29,36,45,52,60),(36,43,52,55,62),(38,45,52,57,65),(31,38,46,53,62),
    (34,41,48,53,62),(36,43,50,55,64),(33,40,50,55,64),(33,40,49,55,62)]
THEME = [
    (0,69),(1.5,72),(3,76),(5,74),(8.5,69),(10,65),(11,62),(14,60),
    (16,62),(18.5,65),(20,67),(23,64),(24,62),(27,60),(29,57),
    (32,69),(33,72),(35,76),(36,77),(38,81),(40.5,79),(43,76),(44,74),
    (48,70),(49.5,69),(50,65),(52,64),(54.5,60),(57,62),(61,61),
    (66,69),(67.5,72),(69,77),(72,74),(75,69),(76,67),(81,65),(83,69),
    (88,70),(89.5,74),(91,77),(92,76),(94,74),(95.5,72),
    (96,69),(98,72),(100,67),(102,64),(104,62),(106,65),(108,69),
    (111,67),(113,65),(115,60),(117,62),(120,64),(124,61)]

def play(start, midi, length, level, pan, voice):
    t = np.arange(int(SR*length*BEAT))/SR
    f = 440 * 2**((midi-69)/12)
    phase = TAU*f*t
    tau = t / t[-1]
    stop = np.minimum(1.,(1-tau)*6)**2
    if voice in ('keys','bell'):
        ratios = (1,2.002,3.007,4.027,5.06,6.11) if voice=='keys' else (1,2.01,3.015,4.181,5.43)
        note = np.zeros_like(t)
        for i,ratio in enumerate(ratios):
            note += np.sin(phase*ratio)*np.exp(-t*(.83+.63*i))/((i+1)**1.72)
        note += np.sin(phase*1.0017)*np.exp(-1.08*t)*.37
        note *= (1-np.exp(-t*79))*stop
    elif voice=='drum':
        note = np.sin(phase+16*(1-np.exp(-t*18)))*np.exp(-t*3.7)*np.minimum(1.,t*55)*stop
    else:
        phase += .13*np.sin(TAU*t*4.64+rng.uniform(0,TAU))*np.minimum(t,1)+.31*np.sin(4*t)
        note = np.zeros_like(t)
        for i,gain in enumerate([1,.44,.26,.13,.09,.054,.034,.023,.01] if voice=='bow' else [1,.29,.11,.05]):
            detune = rng.uniform(-.0018,.0018)
            note += gain*np.sin((1.+i)*(1.+detune)*phase+rng.uniform(0,TAU))
        note *= np.sin(np.pi*tau)**1.45*(.88+.12*np.sin(TAU*t*.53))
    idx = round(SR*BEAT*start) + int(rng.normal(0,SR*.011))
    lo = idx%N
    count = min(N-lo,len(t))
    for side,gain in enumerate([np.sqrt(1-pan),np.sqrt(pan)]):
        track[side,lo:lo+count] += note[:count]*level*gain
        if count<len(t):
            track[side,:len(t)-count] += note[count:]*level*gain

def write(layer):
    for side in [0,1]:
        # Circular convolution wraps the reverb tail over the downbeat of the loop.
        t = np.arange(4*SR)/SR
        impulse = rng.normal(size=t.size)*np.exp(-t*1.86)
        impulse = np.convolve(impulse,np.hanning(16)/8,mode='same')
        impulse[:1508] = 0.
        impulse *= .0024
        impulse[0] = 1.
        impulse[round(SR*(.35+side*.074))] = .19
        impulse[round(SR*(.78-side*.079))] = .105
        track[side] = np.fft.irfft(np.fft.rfft(track[side])*np.fft.rfft(impulse,n=N),n=N)
    track[:] *= min(.62/abs(track).max(),.094/track.std())
    print(layer, 'RMS',track.std(),'peak',abs(track).max(),flush=True)
    subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ac','2','-ar',str(SR),
                    '-i','pipe:0','-c:a','libvorbis','-q:a','5','-metadata','title=Tidal Memory - '+layer,
                    str(OUT/(layer+'.ogg'))],input=track.T.astype('<f4').tobytes(),check=True)

for layer in ['undertow','daybreak','cavern','squall']:
    track = np.zeros((2,N))
    for bar,chord in enumerate(CHORDS):
        at = bar*4
        root,fifth,a,b,c = chord
        if layer=='undertow':
            for i,key in enumerate(chord):
                play(at-1.28+i*.079,key,6.45,[.57,.34,.28,.24,.19][i],[.5,.37,.66,.2,.79][i],'bow' if i<2 else 'pad')
        elif layer=='daybreak':
            if bar%8 not in (3,7):
                for j,k in enumerate([a,b,c,b]):
                    play(at+.5+j*.5,k+12,4,.092 if j%2 else .14,.26+j*.12,'keys')
        elif layer=='cavern':
            play(at-.64,root,6,.46,.48,'pad')
            if bar%4!=3:
                play(at+.75,c,5,.22,.23,'bell')
                play(at+2.5,b+12,6,.081,.76,'bell')
        else:
            for count in [0,1.5,2,3.25]:
                play(at+count,root-5,2,.6 if count==0 else .22,.47,'drum')
                play(at+count-.19,fifth,1.6,.26,.37,'bow')
            play(at+.25,b,4,.14,.68,'bow')
    if layer in ('daybreak','cavern'):
        for i,(at,key) in enumerate(THEME):
            if layer=='daybreak':
                play(at,key,6,.46 if i%3==0 else .35,.53,'keys')
                if i%4==0:
                    play(at-.31,key-12,4.75,.22,.37,'bow')
            elif i%3==0:
                play(at-1,key-12,6,.31,.67,'bow')
    write(layer)
