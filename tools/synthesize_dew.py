"""Rebuild the original hics Dew cues. NumPy is needed only for authoring."""
import json
from pathlib import Path
import wave
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'shell/assets/sounds/dew'
RATE = 48000
# A pentatonic palette. Related actions share a timbre and opposite contours.
SCORES = {
    'login': (50, 57, 64, 69, 76), 'unlock': (57, 64, 74), 'resume': (54, 59, 66),
    'message': (81, 86), 'critical': (78, 74, 81), 'capture': (88, 81),
    'batteryLow': (71, 66, 62), 'batteryFull': (66, 73, 78), 'plug': (59, 71),
    'unplug': (71, 59), 'microphone': (66, 69), 'volume': (76,),
    'click': (74,), 'globalKey': (62,), 'globalClick': (69,),
    'installStart': (62, 69, 71), 'installDone': (69, 74, 78, 86),
    'installFail': (69, 65, 57), 'jobDone': (74, 81, 86), 'jobFailed': (69, 65),
    'recordDone': (78, 74, 69), 'trash': (62, 54), 'wallpaper': (69, 76, 78),
    'audioInput': (67, 74), 'audioOutput': (69, 78), 'dashboardTab': (79,),
    'workspace': (69, 74), 'moveworkspace': (76, 81), 'movewindow': (74, 76),
    'focusedmon': (66, 71), 'activelayout': (78,), 'activespecial': (67, 74, 79)
}
for first, last, note, interval in [
    ('usbIn','usbOut',62,7), ('btOn','btOff',71,5), ('btConnected','btDisconnected',74,9),
    ('netOn','netOff',66,8), ('wifiOn','wifiOff',69,7), ('monitoradded','monitorremoved',59,12),
    ('unmute','mute',69,5), ('openwindow','closewindow',71,3),
    ('createworkspace','destroyworkspace',64,10)
]:
    SCORES[first] = (note, note+interval)
    SCORES[last] = SCORES[first][::-1]
for panel, note in zip(('launcher','session','dashboard','utilities','sidebar','clipboard','overview'),
                       (74, 71, 69, 66, 64, 62, 59)):
    SCORES[panel+'Open'] = (note, note+7)
    SCORES[panel+'Close'] = (note+7, note)


def synthesize(key, notes):
    touch = key in ('globalKey','globalClick','click','volume')
    short = key.endswith(('Open','Close')) or key.lower().endswith(('window','workspace')) or key in (
        'dashboardTab','capture','activelayout','focusedmon','activespecial','trash')
    spacing, tail = ((0, .048) if touch else (.042, .16) if short else
                     (.14, .93) if key == 'login' else (.093, .52))
    length = round((spacing*(len(notes)-1) + tail)*RATE)
    stereo = np.zeros((length, 2))
    rng = np.random.default_rng(sum(map(ord, key)))
    for i, midi in enumerate(notes):
        offset = round(i*spacing*RATE)
        t = np.arange(length-offset)/RATE
        freq = 440 * 2**((midi-69)/12)
        # Pitch settles after a soft strike, upper partials decay first.
        phase = 2*np.pi*freq*(t + (.002 if touch else .00045)*(1-np.exp(-160*t)))
        strike = rng.standard_normal(len(t))
        strike = np.convolve(strike, np.hanning(12)/6, mode='same')
        body = np.sin(phase) + .27*np.sin(phase*2.008)*np.exp(-15*t)
        body += .11*np.sin(phase*3.98)*np.exp(-38*t)
        body += (.75 if touch or key in ('trash','capture') else .09)*strike*np.exp(-165*t)
        envelope = (1-np.exp(-t/(.001 if touch else .003)))*np.exp(-6*t/tail)
        pan = .11*(2*i/max(1,len(notes)-1)-1) if len(notes)>1 else 0
        stereo[offset:] += (body*envelope)[:,None]*[1-pan,1+pan]
    if not touch:
        for delay, gain, channel in ((.017,.09,0),(.025,.08,1)):
            k = round(delay*RATE)
            stereo[k:,channel] += stereo[:-k,1-channel]*gain
    stereo[-240:] *= np.linspace(1,0,240)[:,None]
    return stereo * ((.25 if touch else .39 if short else .54)/np.max(np.abs(stereo)))


if __name__ == '__main__':
    data = (ROOT/'shell/services/FeedbackSchema.js').read_text().split('var InterfaceSounds = ')[1]
    events = {r['key'] for r in json.loads(data.strip().rstrip(';')) if r['type']=='bool' and r['key']!='quiet'}
    assert events == SCORES.keys(), events.symmetric_difference(SCORES)
    OUT.mkdir(exist_ok=True, parents=True)
    for key, notes in SCORES.items():
        with wave.open(str(OUT/(key+'.wav')), 'wb') as sound:
            sound.setparams((2,2,RATE,0,'NONE',''))
            sound.writeframes((synthesize(key,notes)*32767).astype('<i2').tobytes())
