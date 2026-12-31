//! Runs a small picture network from a TensorFlow Lite file, on the processor alone. Knows just
//! the dozen kinds of layer that MediaPipe's face models are made of; anything else is refused.

type R<T> = Result<T, String>;

/// A table in a flatbuffer: `at` is where it starts, fields are found through its list of offsets.
#[derive(Clone, Copy)]
struct Table<'a> {
    b: &'a [u8],
    at: usize,
}

fn u32_at(b: &[u8], i: usize) -> usize {
    b.get(i..i + 4).map_or(0, |x| u32::from_le_bytes([x[0], x[1], x[2], x[3]]) as usize)
}

impl<'a> Table<'a> {
    fn root(b: &'a [u8]) -> Self {
        Table { b, at: u32_at(b, 0) }
    }
    fn field(&self, n: usize) -> Option<usize> {
        let list = (self.at as i64 - u32_at(self.b, self.at) as i32 as i64) as usize;
        let half = |i: usize| self.b.get(i..i + 2).map_or(0, |x| u16::from_le_bytes([x[0], x[1]]) as usize);
        if 4 + n * 2 + 2 > half(list) {
            return None;
        }
        Some(half(list + 4 + n * 2)).filter(|o| *o > 0).map(|o| self.at + o)
    }
    fn int(&self, n: usize, or: i32) -> i32 {
        self.field(n).map_or(or, |i| u32_at(self.b, i) as i32)
    }
    fn byte(&self, n: usize) -> i8 {
        self.field(n).and_then(|i| self.b.get(i)).map_or(0, |x| *x as i8)
    }
    fn follow(&self, i: usize) -> usize {
        i + u32_at(self.b, i)
    }
    fn table(&self, n: usize) -> Option<Table<'a>> {
        self.field(n).map(|i| Table { b: self.b, at: self.follow(i) })
    }
    fn list(&self, n: usize) -> (usize, usize) {
        self.field(n).map_or((0, 0), |i| (self.follow(i) + 4, u32_at(self.b, self.follow(i)).min(self.b.len())))
    }
    fn tables(&self, n: usize) -> Vec<Table<'a>> {
        let (at, len) = self.list(n);
        (0..len).map(|k| Table { b: self.b, at: self.follow(at + k * 4) }).collect()
    }
    fn ints(&self, n: usize) -> Vec<i32> {
        let (at, len) = self.list(n);
        (0..len).map(|k| u32_at(self.b, at + k * 4) as i32).collect()
    }
    fn bytes(&self, n: usize) -> &'a [u8] {
        let (at, len) = self.list(n);
        self.b.get(at..at + len).unwrap_or(&[])
    }
}

fn half(h: u16) -> f32 {
    let (s, e, m) = ((h as u32 & 0x8000) << 16, (h >> 10) & 31, h as u32 & 1023);
    match e {
        0 => (m as f32) * 2f32.powi(-24) * if s > 0 { -1.0 } else { 1.0 },
        31 => f32::from_bits(s | 0x7f80_0000 | m << 13),
        _ => f32::from_bits(s | (e as u32 + 112) << 23 | m << 13),
    }
}

/// Window, step, and how far it reaches out at the upper and left edge.
#[derive(Clone, Copy, Debug)]
struct Window {
    size: (usize, usize),
    step: (usize, usize),
    same: bool,
}

const WIDE: usize = 16;

enum Layer {
    Conv { w: Vec<[f32; WIDE]>, bias: Vec<f32>, win: Window, act: i8 },
    Deep { w: Vec<f32>, bias: Vec<f32>, win: Window, act: i8 },
    Relu,
    Prelu(Vec<f32>),
    Add { act: i8 },
    Pad([usize; 8]),
    Max(Window),
    Logistic,
    Reshape,
    Join,
}

struct Step {
    layer: Layer,
    from: Vec<usize>,
    to: usize,
}

/// height, width, depth
type Shape = [usize; 3];

pub struct Net {
    shapes: Vec<Shape>,
    steps: Vec<Step>,
    input: usize,
    outputs: Vec<usize>,
    held: Vec<Vec<f32>>,
    /// The step after which a tensor isn't needed any more.
    done: Vec<usize>,
}

impl Net {
    pub fn open(file: &[u8]) -> R<Net> {
        if file.get(4..8) != Some(b"TFL3") {
            return Err("not a TensorFlow Lite file".into());
        }
        let model = Table::root(file);
        let (codes, buffers) = (model.tables(1), model.tables(4));
        let graph = *model.tables(2).first().ok_or("no graph")?;
        let tensors = graph.tables(0);
        let kind = |o: &Table| {
            codes.get(o.int(0, 0) as usize).map_or(-1, |c| c.int(3, 0).max(c.byte(0) as i32))
        };
        let shape = |t: usize| -> Shape {
            let s: Vec<usize> = tensors[t].ints(0).iter().map(|x| (*x).max(1) as usize).collect();
            match s.len() {
                4 => [s[1], s[2], s[3]],
                3 => [1, s[1], s[2]],
                2 => [1, 1, s[1]],
                _ => [1, 1, s.iter().product()],
            }
        };
        // Numbers that belong to the model: as they are, or half as long and made whole first.
        let mut whole: Vec<Option<usize>> = vec![None; tensors.len()];
        let steps_raw = graph.tables(3);
        for o in &steps_raw {
            if kind(o) == 6 {
                whole[o.ints(2)[0] as usize] = Some(o.ints(1)[0] as usize);
            }
        }
        let raw = |t: usize| -> (usize, &[u8]) {
            let t = whole[t].unwrap_or(t);
            (t, buffers.get(tensors[t].int(2, 0) as usize).map_or(&[][..], |b| b.bytes(0)))
        };
        let numbers = |t: usize| -> R<Vec<f32>> {
            let (t, b) = raw(t);
            Ok(match tensors[t].byte(1) {
                0 => b.as_chunks::<4>().0.iter().map(|x| f32::from_le_bytes(*x)).collect(),
                1 => b.as_chunks::<2>().0.iter().map(|x| half(u16::from_le_bytes(*x))).collect(),
                k => return Err(format!("numbers of kind {k}")),
            })
        };
        let mut steps = Vec::new();
        for o in &steps_raw {
            let (from, to) = (o.ints(1), o.ints(2));
            let from: Vec<usize> = from.iter().filter(|x| **x >= 0).map(|x| *x as usize).collect();
            let to = to[0] as usize;
            let opt = o.table(4).unwrap_or(Table { b: file, at: 0 });
            let filter = |n: usize| -> Vec<usize> { tensors[from[n]].ints(0).iter().map(|x| *x as usize).collect() };
            let mut keep = 1;
            let layer = match kind(o) {
                6 => continue,
                3 => {
                    let (f, w) = (filter(1), numbers(from[1])?);
                    if opt.int(4, 1) != 1 || opt.int(5, 1) != 1 {
                        return Err("a window with gaps".into());
                    }
                    let (co, taps, ci) = (f[0], f[1] * f[2], f[3]);
                    // Sixteen that go out lie together, for each place and each that comes in.
                    let mut turned = vec![[0.0; WIDE]; co.div_ceil(WIDE) * taps * ci];
                    for a in 0..co {
                        for t in 0..taps {
                            for c in 0..ci {
                                turned[(a / WIDE * taps + t) * ci + c][a % WIDE] = w[(a * taps + t) * ci + c];
                            }
                        }
                    }
                    let bias = from.get(2).map_or(Ok(vec![0.0; co]), |b| numbers(*b))?;
                    Layer::Conv { w: turned, bias, act: opt.byte(3), win: Window { size: (f[1], f[2]), step: (opt.int(2, 1) as usize, opt.int(1, 1) as usize), same: opt.byte(0) == 0 } }
                }
                4 => {
                    let f = filter(1);
                    if opt.int(3, 1) != 1 && shape(from[0])[2] != f[3] || opt.int(5, 1) != 1 || opt.int(6, 1) != 1 {
                        return Err("a window with gaps".into());
                    }
                    let bias = from.get(2).map_or(Ok(vec![0.0; f[3]]), |b| numbers(*b))?;
                    Layer::Deep { w: numbers(from[1])?, bias, act: opt.byte(4), win: Window { size: (f[1], f[2]), step: (opt.int(2, 1) as usize, opt.int(1, 1) as usize), same: opt.byte(0) == 0 } }
                }
                19 => Layer::Relu,
                54 => Layer::Prelu(numbers(from[1])?),
                0 => {
                    keep = 2;
                    Layer::Add { act: opt.byte(0) }
                }
                34 => {
                    let p: Vec<usize> = raw(from[1]).1.as_chunks::<4>().0.iter().map(|x| i32::from_le_bytes(*x) as usize).collect();
                    Layer::Pad(p.try_into().map_err(|_| "an edge of another kind")?)
                }
                17 => Layer::Max(Window { size: (opt.int(4, 1) as usize, opt.int(3, 1) as usize), step: (opt.int(2, 1) as usize, opt.int(1, 1) as usize), same: opt.byte(0) == 0 }),
                14 => Layer::Logistic,
                22 => Layer::Reshape,
                2 => {
                    keep = from.len();
                    Layer::Join
                }
                k => return Err(format!("a layer of kind {k}")),
            };
            steps.push(Step { layer, from: from[..keep.min(from.len())].to_vec(), to });
        }
        let outputs: Vec<usize> = graph.ints(2).iter().map(|x| *x as usize).collect();
        let mut done = vec![0; tensors.len()];
        for (i, s) in steps.iter().enumerate() {
            for f in &s.from {
                done[*f] = i;
            }
        }
        for o in &outputs {
            done[*o] = usize::MAX;
        }
        Ok(Net {
            shapes: (0..tensors.len()).map(shape).collect(),
            input: graph.ints(1)[0] as usize,
            held: vec![Vec::new(); tensors.len()],
            steps,
            outputs,
            done,
        })
    }

    /// height, width and depth of the picture it takes.
    pub fn takes(&self) -> Shape {
        self.shapes[self.input]
    }

    pub fn out(&self, n: usize) -> &[f32] {
        &self.held[self.outputs[n]]
    }

    pub fn run(&mut self, picture: &[f32]) {
        let mut held = std::mem::take(&mut self.held);
        held[self.input].clear();
        held[self.input].extend_from_slice(picture);
        for (i, s) in self.steps.iter().enumerate() {
            let mut out = std::mem::take(&mut held[s.to]);
            let shape = self.shapes[s.to];
            let a = &held[s.from[0]];
            let from = self.shapes[s.from[0]];
            match &s.layer {
                Layer::Conv { w, bias, win, act } => {
                    conv(a, from, &mut out, shape, w, bias, *win);
                    clip(&mut out, *act);
                }
                Layer::Deep { w, bias, win, act } => {
                    deep(a, from, &mut out, shape, w, bias, *win);
                    clip(&mut out, *act);
                }
                Layer::Relu => {
                    out.clear();
                    out.extend(a.iter().map(|x| x.max(0.0)));
                }
                Layer::Prelu(k) => {
                    out.clear();
                    out.extend_from_slice(a);
                    for px in out.chunks_exact_mut(k.len()) {
                        for (x, k) in px.iter_mut().zip(k) {
                            *x = if *x < 0.0 { *x * k } else { *x };
                        }
                    }
                }
                Layer::Add { act } => {
                    out.clear();
                    out.extend(a.iter().zip(&held[s.from[1]]).map(|(a, b)| a + b));
                    clip(&mut out, *act);
                }
                Layer::Pad(p) => {
                    out.clear();
                    out.resize(shape.iter().product(), 0.0);
                    for y in 0..from[0] {
                        for x in 0..from[1] {
                            let (f, t) = ((y * from[1] + x) * from[2], ((y + p[2]) * shape[1] + x + p[4]) * shape[2] + p[6]);
                            out[t..t + from[2]].copy_from_slice(&a[f..f + from[2]]);
                        }
                    }
                }
                Layer::Max(win) => most(a, from, &mut out, shape, *win),
                Layer::Logistic => {
                    out.clear();
                    out.extend(a.iter().map(|x| 1.0 / (1.0 + (-x).exp())));
                }
                Layer::Reshape => {
                    out.clear();
                    out.extend_from_slice(a);
                }
                // One list after the other.
                Layer::Join => {
                    out.clear();
                    for f in &s.from {
                        out.extend_from_slice(&held[*f]);
                    }
                }
            }
            for f in &s.from {
                if self.done[*f] == i {
                    held[*f].clear();
                }
            }
            held[s.to] = out;
        }
        self.held = held;
    }
}

fn clip(out: &mut [f32], act: i8) {
    match act {
        1 => out.iter_mut().for_each(|x| *x = x.max(0.0)),
        3 => out.iter_mut().for_each(|x| *x = x.clamp(0.0, 6.0)),
        _ => {}
    }
}

/// How much of the window lies before the first point.
fn before(win: Window, from: Shape, to: Shape) -> (usize, usize) {
    if !win.same {
        return (0, 0);
    }
    let one = |n: usize, m: usize, k: usize, s: usize| ((m - 1) * s + k).saturating_sub(n) / 2;
    (one(from[0], to[0], win.size.0, win.step.0), one(from[1], to[1], win.size.1, win.step.1))
}

/// Calls for every point that goes out with every point of its window that lies in the picture.
#[inline(always)]
fn each(from: Shape, to: Shape, win: Window, mut f: impl FnMut(usize, usize, usize)) {
    let (up, left) = before(win, from, to);
    for y in 0..to[0] {
        for x in 0..to[1] {
            let o = y * to[1] + x;
            for ky in 0..win.size.0 {
                let Some(iy) = (y * win.step.0 + ky).checked_sub(up).filter(|i| *i < from[0]) else { continue };
                for kx in 0..win.size.1 {
                    let Some(ix) = (x * win.step.1 + kx).checked_sub(left).filter(|i| *i < from[1]) else { continue };
                    f(o, ky * win.size.1 + kx, iy * from[1] + ix);
                }
            }
        }
    }
}

fn conv(a: &[f32], from: Shape, out: &mut Vec<f32>, to: Shape, w: &[[f32; WIDE]], bias: &[f32], win: Window) {
    let (ci, co) = (from[2], to[2]);
    out.clear();
    for _ in 0..to[0] * to[1] {
        out.extend_from_slice(bias);
    }
    let taps = win.size.0 * win.size.1;
    each(from, to, win, |o, tap, i| {
        let src = &a[i * ci..(i + 1) * ci];
        for (n, px) in out[o * co..(o + 1) * co].chunks_mut(WIDE).enumerate() {
            let at = (n * taps + tap) * ci;
            let mut sum = [0.0f32; WIDE];
            for (s, w) in src.iter().zip(&w[at..at + ci]) {
                for k in 0..WIDE {
                    sum[k] = and(sum[k], *s, w[k]);
                }
            }
            for (p, s) in px.iter_mut().zip(sum) {
                *p += s;
            }
        }
    });
}

/// a + b × c, in one go where the processor can.
#[inline(always)]
fn and(a: f32, b: f32, c: f32) -> f32 {
    if cfg!(target_arch = "aarch64") { b.mul_add(c, a) } else { a + b * c }
}

fn deep(a: &[f32], from: Shape, out: &mut Vec<f32>, to: Shape, w: &[f32], bias: &[f32], win: Window) {
    let c = to[2];
    let ci = from[2];
    out.clear();
    for _ in 0..to[0] * to[1] {
        out.extend_from_slice(bias);
    }
    each(from, to, win, |o, tap, i| {
        let (px, src, w) = (&mut out[o * c..(o + 1) * c], &a[i * ci..(i + 1) * ci], &w[tap * c..(tap + 1) * c]);
        if ci == c {
            for ((p, s), w) in px.iter_mut().zip(src).zip(w) {
                *p += s * w;
            }
        } else {
            let k = c / ci;
            for (n, (p, w)) in px.iter_mut().zip(w).enumerate() {
                *p += src[n / k] * w;
            }
        }
    });
}

fn most(a: &[f32], from: Shape, out: &mut Vec<f32>, to: Shape, win: Window) {
    let c = to[2];
    out.clear();
    out.resize(to.iter().product(), f32::NEG_INFINITY);
    each(from, to, win, |o, _, i| {
        for (p, s) in out[o * c..(o + 1) * c].iter_mut().zip(&a[i * c..(i + 1) * c]) {
            *p = p.max(*s);
        }
    });
}
