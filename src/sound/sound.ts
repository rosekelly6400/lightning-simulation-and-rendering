export var audioContext: AudioContext;
import { WaveFile } from 'wavefile';
import { writeFile } from 'node:fs/promises';


export async function initWebAudio() {
    audioContext = new AudioContext();
    // add master control volume?

}
export async function resumeAudio() {
    if (audioContext.state === 'suspended') await audioContext.resume();
}

// TODO: tom, use this to play the actual AudioBuffer object
export async function play(buffer: AudioBuffer)
{
    await resumeAudio();

    const src = audioContext.createBufferSource();
    src.buffer = buffer;
    src.connect(audioContext.destination);

    src.start();

}

// float32array[] -> AudioBuffer
export function bufferFromSamples(
    channels: Float32Array[],
    sampleRate: number = audioContext.sampleRate
): AudioBuffer {
    // assume channels have the same length
    const buf = audioContext.createBuffer(channels.length, channels[0].length, sampleRate);
    channels.forEach((samples, i) => buf.copyToChannel(samples as Float32Array<ArrayBuffer>, i));
    return buf;
}

// placeholder debug sound: 1s decaying 440 Hz tone, returned as 2 channels (stereo)
export function generateDefaultSound()
{
    const frames = Math.floor(audioContext.sampleRate * 1.0);
    const samples = new Float32Array(frames);
    for (let i = 0; i < frames; i++) {
        const t = i / audioContext.sampleRate;
        samples[i] = Math.sin(2 * Math.PI * 440 * t) * Math.exp(-6 * t);
    }
    return [samples, samples];
}

  // read from wav file
export async function bufferFromWAV(
    url: string,
    seconds: number = 3
): Promise<Float32Array<ArrayBuffer>> 
{
    const res = await fetch(url);
if (!res.ok) throw new Error(`failed to load ${url}: ${res.status}`);

const data = await res.arrayBuffer();
const magic = new TextDecoder().decode(data.slice(0, 4));
console.log(url, res.headers.get('content-type'), data.byteLength, 'bytes, starts with:', magic);

if (magic !== 'RIFF') {
    throw new Error(`${url} is not a WAV file (got "${magic}", content-type ${res.headers.get('content-type')})`);
}
const decoded = await audioContext.decodeAudioData(data);

    // const decoded = await audioContext.decodeAudioData(await res.arrayBuffer());
    const frames = seconds === undefined
        ? decoded.length
        : Math.min(decoded.length, Math.floor(seconds * decoded.sampleRate));

    const out = new Float32Array(frames);
    for (let c = 0; c < decoded.numberOfChannels; c++) {
        const ch = decoded.getChannelData(c);
        for (let i = 0; i < frames; i++) out[i] += ch[i] / decoded.numberOfChannels;
    }
    return out;
}

export class AudioHandler {
    private dt: number;

    constructor(dtime: number) {
        this.dt = dtime;
    }

    // one-pole lowpass: y[i] = y[i-1] + alpha * (x[i] - y[i-1])
    // alpha = 1 - exp(-2*pi*fc*dt) matches the analog RC cutoff at fc
    private lowpass(data: Float32Array, cutoffHz: number, stages: number = 1): Float32Array {
        const alpha = 1 - Math.exp(-2 * Math.PI * cutoffHz * this.dt);
        let out = Float32Array.from(data);   // copy, don't touch og

        for (let s = 0; s < stages; s++) {
            let y = out[0];                  // start at first sample to avoid a startup transient
            for (let i = 0; i < out.length; i++) {
                y += alpha * (out[i] - y);
                out[i] = y;
            }
        }
        return out;
    }

    // resample to a fixed rate so pitch doesn't depend on dt
    private resample(data: Float32Array, fsOut: number): Float32Array {
        const ratio = 1 / this.dt / fsOut;       // sim samples per output sample
        const n = data.length;
        const outLen = Math.floor(n / ratio);
        const out = new Float32Array(outLen);

        if (ratio <= 1) {
            // upsampling: linear interpolation
            for (let j = 0; j < outLen; j++) {
                const pos = j * ratio;
                const i = Math.floor(pos);
                const f = pos - i;
                out[j] = data[i] * (1 - f) + data[Math.min(i + 1, n - 1)] * f;
            }
        } else {
            // downsampling: box average over one output period (crude anti-alias)
            const win = Math.round(ratio);
            for (let j = 0; j < outLen; j++) {
                const lo = Math.max(0, Math.floor(j * ratio - win / 2));
                const hi = Math.min(n, lo + win);
                let sum = 0;
                for (let i = lo; i < hi; i++) sum += data[i];
                out[j] = sum / (hi - lo);
            }
        }
        return out;
    }

        // sim-rate samples -> lowpassed, resampled, optionally normalized samples at fsOut
    public process(data: Float32Array, fsOut: number, lowpassHz?: number, normalize = true): Float32Array {
        let src = data;
        if (lowpassHz !== undefined) {
            src = this.lowpass(src, Math.min(lowpassHz, 0.45 * fsOut), 2);
        }
        const out = this.resample(src, fsOut);

        if (normalize) {
            let peak = 0;
            for (let i = 0; i < out.length; i++) peak = Math.max(peak, Math.abs(out[i]));
            if (peak > 0) for (let i = 0; i < out.length; i++) out[i] /= peak;
        }
        return out;
    }

    // exports to a wav file and downloads
    public save_recording(data: Float32Array,
        name: string = "recording",
        normalize: boolean = true,
        fsOut: number = 44100,
        lowpassHz?: number
    ): void {
        const data_resampled = this.process(data, fsOut, lowpassHz, normalize);
        const n = data_resampled.length;

        const dataBytes = n * 2;
        const buf = new ArrayBuffer(44 + dataBytes);
        const v = new DataView(buf);
        const str = (off: number, s: string) => {
            for (let i = 0; i < s.length; i++) v.setUint8(off + i, s.charCodeAt(i));
        };

        str(0, "RIFF");  v.setUint32(4, 36 + dataBytes, true);  str(8, "WAVE");
        str(12, "fmt "); v.setUint32(16, 16, true);
        v.setUint16(20, 1, true);
        v.setUint16(22, 1, true);
        v.setUint32(24, fsOut, true);
        v.setUint32(28, fsOut * 2, true);
        v.setUint16(32, 2, true);
        v.setUint16(34, 16, true);
        str(36, "data"); v.setUint32(40, dataBytes, true);

        for (let i = 0; i < n; i++) {
            const s = Math.max(-1, Math.min(1, data_resampled[i]));
            v.setInt16(44 + i * 2, s < 0 ? s * 0x8000 : s * 0x7fff, true);
        }

        const url = URL.createObjectURL(new Blob([buf], { type: "audio/wav" }));
        const a = document.createElement("a");
        a.href = url;
        a.download = name.endsWith(".wav") ? name : `${name}.wav`;
        document.body.appendChild(a);
        a.click();
        a.remove();
        URL.revokeObjectURL(url);
    }

}