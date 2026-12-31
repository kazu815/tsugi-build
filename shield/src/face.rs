//! Finds a face that may lie on its side, at the edge of a very wide picture, and says where its
//! eyes are. The way of the trial page (Tracker and eyePose there), with the same two models from
//! MediaPipe, so that the app reads what the trial read. Pictures stay in memory and go nowhere.

use crate::net::Net;
use std::f32::consts::{FRAC_PI_2, PI};

type P = [f32; 2];

/// The side of the piece that is cut out, in its own points.
const S: f32 = 512.0;
const LIMIT: f32 = 125.0 * PI / 180.0;
/// Between the outer corners of both eyes, in millimetres, on average.
const EYE_CORNERS: f32 = 88.9;
const SURE: f32 = 0.3;

fn wrap(a: f32) -> f32 {
    a - 2.0 * PI * (a / (2.0 * PI)).round()
}
fn mid(a: P, b: P) -> P {
    [(a[0] + b[0]) / 2.0, (a[1] + b[1]) / 2.0]
}
fn far(a: P, b: P) -> f32 {
    (a[0] - b[0]).hypot(a[1] - b[1])
}
fn unit(a: [f32; 3]) -> [f32; 3] {
    let l = a.iter().map(|x| x * x).sum::<f32>().sqrt().max(1e-9);
    a.map(|x| x / l)
}
fn apart(a: [f32; 3], b: [f32; 3]) -> f32 {
    (0..3).map(|i| (a[i] - b[i]).powi(2)).sum::<f32>().sqrt()
}

/// A camera's picture, and the same at half the size, a quarter …
#[derive(Default)]
struct Picture {
    levels: Vec<(usize, usize, Vec<[u8; 4]>)>,
}

impl Picture {
    /// Blue, green, red and one more in each point.
    fn take(&mut self, bgra: &[u8], w: usize, h: usize, stride: usize) {
        let mut old = std::mem::take(&mut self.levels).into_iter().map(|l| l.2);
        let mut fresh = || {
            let mut v = old.next().unwrap_or_default();
            v.clear();
            v
        };
        let mut first = fresh();
        for y in 0..h {
            first.extend_from_slice(bgra[y * stride..y * stride + w * 4].as_chunks::<4>().0);
        }
        self.levels.push((w, h, first));
        while let Some((w, h, a)) = self.levels.last().filter(|l| l.0.min(l.1) >= 240) {
            let (nw, nh) = (w / 2, h / 2);
            let mut b = fresh();
            for y in 0..nh {
                let (r0, r1) = (&a[y * 2 * w..][..nw * 2], &a[(y * 2 + 1) * w..][..nw * 2]);
                b.extend(r0.as_chunks::<2>().0.iter().zip(r1.as_chunks::<2>().0).map(|(p, q)| {
                    let mut o = [0; 4];
                    for k in 0..4 {
                        o[k] = ((p[0][k] as u16 + p[1][k] as u16 + q[0][k] as u16 + q[1][k] as u16 + 2) / 4) as u8;
                    }
                    o
                }));
            }
            self.levels.push((nw, nh, b));
        }
    }

    /// Red, green and blue from 0 to 255 at a point of the full picture; grey beside it.
    #[inline(always)]
    fn at(&self, level: usize, x: f32, y: f32) -> [f32; 3] {
        let (w, h, a) = &self.levels[level];
        let k = 1.0 / (1 << level) as f32;
        let (x, y) = (x * k - 0.5, y * k - 0.5);
        if x < -0.5 || y < -0.5 || x > *w as f32 - 0.5 || y > *h as f32 - 0.5 {
            return [85.0; 3];
        }
        let (x, y) = (x.clamp(0.0, *w as f32 - 1.0), y.clamp(0.0, *h as f32 - 1.0));
        let (i, j) = (x as usize, y as usize);
        let (u, v) = (x - i as f32, y - j as f32);
        let (i1, j1) = ((i + 1).min(w - 1), (j + 1).min(h - 1));
        let (p, q, r, s) = (a[j * w + i], a[j * w + i1], a[j1 * w + i], a[j1 * w + i1]);
        let mut o = [0.0; 3];
        for (n, o) in o.iter_mut().enumerate() {
            let c = 2 - n;
            *o = (p[c] as f32 * (1.0 - u) + q[c] as f32 * u) * (1.0 - v) + (r[c] as f32 * (1.0 - u) + s[c] as f32 * u) * v;
        }
        o
    }

    /// A square of `n` points; `m` goes from its points to the picture, `c` is its middle there.
    fn cut(&self, n: usize, c: P, m: [f32; 4], out: &mut Vec<f32>, scale: f32, less: f32) {
        out.clear();
        let step = (m[0] * m[3] - m[1] * m[2]).abs().sqrt();
        let level = (step.max(1.0).log2().round() as usize).min(self.levels.len() - 1);
        let half = n as f32 / 2.0 - 0.5;
        for y in 0..n {
            for x in 0..n {
                let (u, v) = (x as f32 - half, y as f32 - half);
                let p = self.at(level, c[0] + m[0] * u + m[1] * v, c[1] + m[2] * u + m[3] * v);
                out.extend(p.map(|x| x * scale - less));
            }
        }
    }
}

#[derive(Clone, Copy)]
struct View {
    theta: f32,
    c: P,
    side: f32,
}

/// Where a face is in a piece, in the piece's points.
#[derive(Clone, Copy, Debug)]
struct Hit {
    score: f32,
    a: P,
    b: P,
    middle: P,
    width: f32,
    height: f32,
}

#[derive(Clone, Copy)]
struct State {
    score: f32,
    theta: f32,
    c: P,
    size: f32,
}

/// What was read off a face, in points of the picture.
#[derive(Clone, Copy, Debug)]
struct Read {
    mid: P,
    pair: [P; 2],
    corners: [P; 2],
    dz: f32,
    d3: f32,
    theta: f32,
    open: f32,
    /// Above zero it is a face at all, around ten one that is seen well.
    sure: f32,
    mouth: Mouth,
}

/// The gap between the lips by the mouth's width, and what is seen in it: how bright and how
/// much redder than the cheeks.
#[derive(Clone, Copy, Debug, Default)]
pub struct Mouth {
    pub gap: f32,
    pub light: f32,
    pub red: f32,
}

#[derive(Clone, Copy, Debug)]
pub struct Seen {
    /// Halfway between the eyes, from the camera: x to the right of the screen, y down, z towards the person; millimetres.
    pub eye: [f32; 3],
    /// From the left eye to the right one, as the person has them.
    pub line: [f32; 3],
    /// How far the eyes are open: height by width, the wider one.
    pub open: f32,
    pub mouth: Mouth,
    /// Between the outer corners of the eyes, in points of the picture.
    pub size: f32,
}

pub struct Faces {
    detector: Net,
    marks: Net,
    picture: Picture,
    input: Vec<f32>,
    w: f32,
    h: f32,
    f: f32,
    st: Option<State>,
    miss: u32,
    wait: u32,
    jump: u32,
    unsure: bool,
    last: Option<f32>,
    n: u32,
}

impl Faces {
    pub fn open(detector: &[u8], marks: &[u8]) -> Result<Faces, String> {
        let (detector, marks) = (Net::open(detector)?, Net::open(marks)?);
        if detector.takes() != [128, 128, 3] || marks.takes() != [256, 256, 3] {
            return Err("other models".into());
        }
        Ok(Faces { detector, marks, picture: Picture::default(), input: Vec::new(), w: 0.0, h: 0.0, f: 1.0, st: None, miss: 0, wait: 0, jump: 0, unsure: false, last: None, n: 0 })
    }

    fn reset(&mut self) {
        self.st = None;
        (self.miss, self.wait, self.jump, self.unsure) = (0, 0, 0, false);
    }
    pub fn forget(&mut self) {
        self.last = None;
        self.reset();
    }

    /// From a piece to the picture. Faces at the edge, drawn outwards by the wide lens, get their shape back.
    fn warp(&self, v: View) -> [f32; 4] {
        let k = v.side / S;
        let (s, c) = v.theta.sin_cos();
        let (s, c) = (s * k, c * k);
        let (dx, dy) = (v.c[0] - self.w / 2.0, v.c[1] - self.h / 2.0);
        let r = dx.hypot(dy);
        let g = if r > 1.0 { 1f32.hypot(r / self.f) - 1.0 } else { 0.0 };
        let (x, y) = if r > 0.0 { (dx / r, dy / r) } else { (0.0, 0.0) };
        let (xx, xy, yy) = (1.0 + g * x * x, g * x * y, 1.0 + g * y * y);
        [xx * c + xy * s, xy * c - xx * s, xy * c + yy * s, yy * c - xy * s]
    }
    fn to_frame(&self, p: P, v: View) -> P {
        let m = self.warp(v);
        let (x, y) = (p[0] - S / 2.0, p[1] - S / 2.0);
        [v.c[0] + m[0] * x + m[1] * y, v.c[1] + m[2] * x + m[3] * y]
    }

    /// The surest face in a piece.
    fn find(&mut self, v: View) -> Option<Hit> {
        let k = S / 128.0;
        self.picture.cut(128, v.c, self.warp(v).map(|x| x * k), &mut self.input, 1.0 / 127.5, 1.0);
        self.detector.run(&self.input);
        let (boxes, scores) = (self.detector.out(0), self.detector.out(1));
        let one = |i: usize| -> Hit {
            let c = if i < 512 { [((i / 2) % 16) as f32 / 16.0 + 1.0 / 32.0, (i / 32) as f32 / 16.0 + 1.0 / 32.0] } else { let j = i - 512; [((j / 6) % 8) as f32 / 8.0 + 1.0 / 16.0, (j / 48) as f32 / 8.0 + 1.0 / 16.0] };
            let b = &boxes[i * 16..(i + 1) * 16];
            let at = |n: usize| [(b[n] / 128.0 + c[0]) * S, (b[n + 1] / 128.0 + c[1]) * S];
            Hit { score: 1.0 / (1.0 + (-scores[i].clamp(-100.0, 100.0)).exp()), a: at(4), b: at(6), middle: at(0), width: b[2] / 128.0 * S, height: b[3] / 128.0 * S }
        };
        let all: Vec<Hit> = (0..scores.len()).filter(|i| scores[*i] > (SURE / (1.0 - SURE)).ln()).map(one).collect();
        let top = *all.iter().max_by(|a, b| a.score.total_cmp(&b.score))?;
        let same = |h: &Hit| {
            let over = |i: usize, p: f32, q: f32| ((top.middle[i] + p / 2.0).min(h.middle[i] + q / 2.0) - (top.middle[i] - p / 2.0).max(h.middle[i] - q / 2.0)).max(0.0);
            let both = over(0, top.width, h.width) * over(1, top.height, h.height);
            both > 0.3 * (top.width * top.height + h.width * h.height - both)
        };
        // Those that mean the same face, weighed by how sure each is.
        let mut o = Hit { score: top.score, a: [0.0; 2], b: [0.0; 2], middle: [0.0; 2], width: 0.0, height: 0.0 };
        let mut sum = 0.0;
        for h in all.iter().filter(|h| same(h)) {
            sum += h.score;
            for i in 0..2 {
                o.a[i] += h.a[i] * h.score;
                o.b[i] += h.b[i] * h.score;
                o.middle[i] += h.middle[i] * h.score;
            }
            o.width += h.width * h.score;
            o.height += h.height * h.score;
        }
        for x in o.a.iter_mut().chain(&mut o.b).chain(&mut o.middle).chain([&mut o.width, &mut o.height]) {
            *x /= sum;
        }
        Some(o)
    }

    /// How surely a face stands upright in a piece.
    fn upright(&mut self, v: View) -> f32 {
        self.find(v).filter(|r| (r.b[1] - r.a[1]).atan2(r.b[0] - r.a[0]).abs() < 0.61).map_or(0.0, |r| r.score)
    }

    /// Looks everywhere, four ways round. The finder alone takes hair and pattern for a face that
    /// lies some other way, so the likeliest few are read as well: only a real, upright one passes.
    fn acquire(&mut self) {
        let (w, h) = (self.w, self.h);
        let (big, small) = (w.max(h), w.min(h));
        let at = |p: f32, q: f32| if w > h { [p, q] } else { [q, p] };
        let mut met: Vec<State> = Vec::new();
        for round in 0..3 {
            let tiles: Vec<(P, f32)> = match round {
                0 => vec![([w / 2.0, h / 2.0], big)],
                1 => [small / 2.0, big / 2.0, big - small / 2.0].map(|p| (at(p, small / 2.0), small)).to_vec(),
                _ => [big / 4.0, big / 2.0, big * 0.75].iter().flat_map(|p| [big / 4.0, small - big / 4.0].map(|q| (at(*p, q), big / 2.0))).collect(),
            };
            met.clear();
            for i in 0..4 {
                for (c, side) in &tiles {
                    let v = View { theta: i as f32 * FRAC_PI_2, c: *c, side: *side };
                    let Some(r) = self.find(v) else { continue };
                    let an = (r.b[1] - r.a[1]).atan2(r.b[0] - r.a[0]);
                    if an.abs() <= 65.0 * PI / 180.0 {
                        met.push(State { score: r.score, theta: wrap(v.theta + an), c: self.to_frame(mid(r.a, r.b), v), size: r.width * side / S });
                    }
                }
            }
            met.sort_by(|a, b| b.score.total_cmp(&a.score));
            let mut few: Vec<State> = Vec::new();
            for m in &met {
                if few.len() < 6 && !few.iter().any(|f| far(f.c, m.c) < f.size * 0.4 && wrap(f.theta - m.theta).abs() < 0.5) {
                    few.push(*m);
                }
            }
            let mut best: Option<(State, f32)> = None;
            for mut f in few {
                // Cut out again the way it stands, then read.
                let v = View { theta: f.theta, c: f.c, side: f.size * 2.6 };
                let Some(r) = self.find(v) else { continue };
                f.theta = wrap(f.theta + (r.b[1] - r.a[1]).atan2(r.b[0] - r.a[0]));
                f.c = self.to_frame(mid(r.a, r.b), v);
                f.size = r.width * v.side / S;
                let Some(out) = self.read(View { theta: f.theta, c: f.c, side: f.size * 3.0 }) else { continue };
                let mut sure = out.sure.min(15.0);
                // The iPad leans on something: a head is hardly ever upside down.
                if out.theta.abs() > LIMIT {
                    if self.wait < 12 {
                        continue;
                    }
                    sure -= 3.0;
                }
                if self.last.is_some_and(|l| wrap(out.theta - l).abs() > 1.75) {
                    sure -= 3.0;
                }
                if sure > 2.0 && best.is_none_or(|b| sure > b.1) {
                    best = Some((State { theta: out.theta, c: out.mid, size: out.d3 * 1.75, ..f }, sure));
                }
            }
            if let Some((b, _)) = best {
                self.st = Some(b);
                (self.miss, self.wait) = (0, 0);
                self.unsure = self.last.is_some_and(|l| wrap(b.theta - l).abs() > 1.75);
                return;
            }
        }
        self.wait += 1;
    }

    /// `fov`: how wide the camera sees along the longer side, in degrees.
    pub fn look(&mut self, bgra: &[u8], w: usize, h: usize, stride: usize, fov: f32) -> Option<Seen> {
        if w < 64 || h < 64 || stride < w * 4 || bgra.len() < stride * (h - 1) + w * 4 {
            return None;
        }
        self.picture.take(bgra, w, h, stride);
        (self.w, self.h) = (w as f32, h as f32);
        self.f = self.w.max(self.h) / 2.0 / (fov.to_radians() / 2.0).tan();
        let r = self.update()?;
        self.pose(r)
    }

    fn update(&mut self) -> Option<Read> {
        if self.st.is_none() {
            self.acquire();
        }
        let st = self.st?;
        let Some(out) = self.read(View { theta: st.theta, c: st.c, side: st.size * 3.0 }) else {
            self.miss += 1;
            if self.miss > 8 {
                self.reset();
            }
            return None;
        };
        self.miss = 0;
        let mut st = State { score: 1.0, theta: out.theta, c: out.mid, size: (out.d3 * 1.75).max(60.0 * self.w.max(self.h) / 1920.0) };
        // So that it doesn't stay with a face read upside down: from time to time the other three ways are tried.
        let turned = self.last.is_some_and(|l| wrap(st.theta - l).abs() > 0.52);
        self.n += 1;
        self.st = Some(st);
        if self.unsure || turned || self.n.is_multiple_of(4) {
            let mut q = [0.0; 4];
            for (k, q) in q.iter_mut().enumerate() {
                *q = self.upright(View { theta: st.theta + k as f32 * FRAC_PI_2, c: st.c, side: st.size * 3.0 });
            }
            if st.theta.abs() > LIMIT {
                q[0] -= 0.1;
            }
            let k = (0..4).rev().max_by(|i, j| q[*i].total_cmp(&q[*j])).unwrap_or(0);
            if k > 0 && q[k] > q[0] + 0.06 {
                st.theta = wrap(st.theta + k as f32 * FRAC_PI_2);
                self.st = Some(st);
                self.unsure = true;
                return None;
            }
            if q[0] > 0.5 { self.unsure = false } else if turned { self.unsure = true }
        }
        if self.unsure {
            return None;
        }
        // A large turn has to be read the same way a few times.
        if self.last.is_some_and(|l| wrap(st.theta - l).abs() > 1.05) {
            self.jump += 1;
            if self.jump < 4 {
                return None;
            }
        }
        self.jump = 0;
        self.last = Some(st.theta);
        Some(out)
    }

    /// The face's 478 points in a piece.
    fn read(&mut self, v: View) -> Option<Read> {
        // Where the detector sees nothing, the face is taken to be where it was a moment ago.
        let guess = Hit { score: 0.0, a: [0.0; 2], b: [1.0, 0.0], middle: [S / 2.0, S / 2.0 + S * 0.05], width: S / 3.0, height: S / 3.0 };
        let r = self.find(v).unwrap_or(guess);
        let an = (r.b[1] - r.a[1]).atan2(r.b[0] - r.a[0]);
        let side = r.width.max(r.height) * 1.5;
        let (s, c) = an.sin_cos();
        let m = self.warp(v);
        let k = side / 256.0;
        let turn = [c * k, -s * k, s * k, c * k];
        let whole = [m[0] * turn[0] + m[1] * turn[2], m[0] * turn[1] + m[1] * turn[3], m[2] * turn[0] + m[3] * turn[2], m[2] * turn[1] + m[3] * turn[3]];
        self.picture.cut(256, self.to_frame(r.middle, v), whole, &mut self.input, 1.0 / 255.0, 0.0);
        self.marks.run(&self.input);
        let sure = self.marks.out(1)[0];
        if sure < 0.0 {
            return None;
        }
        let out = self.marks.out(0);
        let p = |i: usize| -> P {
            let (x, y) = (out[i * 3] - 128.0, out[i * 3 + 1] - 128.0);
            [r.middle[0] + turn[0] * x + turn[1] * y, r.middle[1] + turn[2] * x + turn[3] * y]
        };
        let z = |i: usize| out[i * 3 + 2] * k;
        let (a, b) = (mid(p(33), p(133)), mid(p(362), p(263)));
        let an = (b[1] - a[1]).atan2(b[0] - a[0]);
        if an.abs() > PI / 3.0 {
            return None;
        }
        let deep = z(33) - z(263);
        let scale = v.side / S;
        let gap = |i, j, k, l| far(p(i), p(j)) / far(p(k), p(l)).max(1e-3);
        let (one, two) = (gap(159, 145, 33, 133), gap(386, 374, 263, 362));
        // The middle of the irises; with narrow eyes, that of the corners.
        let pair = if one.min(two) > 0.13 { [p(468), p(473)] } else { [a, b] };
        let pair = pair.map(|q| self.to_frame(q, v));
        Some(Read {
            mid: mid(pair[0], pair[1]),
            pair,
            theta: wrap(v.theta + an),
            d3: far(p(33), p(263)).hypot(deep) * scale,
            corners: [self.to_frame(p(33), v), self.to_frame(p(263), v)],
            dz: deep * scale,
            open: one.max(two),
            sure,
            mouth: self.mouth(),
        })
    }

    /// Looked up in the upright piece that the points were read from.
    fn mouth(&self) -> Mouth {
        let out = self.marks.out(0);
        let p = |i: usize| -> P { [out[i * 3], out[i * 3 + 1]] };
        let look = |c: P, r: f32| -> [f32; 3] {
            let (mut sum, mut n) = ([0.0; 3], 0.0);
            let r = r.max(1.0) as i32;
            for dy in -r..=r {
                for dx in -r..=r {
                    let (x, y) = (c[0] as i32 + dx, c[1] as i32 + dy);
                    if (0..256).contains(&x) && (0..256).contains(&y) {
                        let i = (y * 256 + x) as usize * 3;
                        (0..3).for_each(|k| sum[k] += self.input[i + k]);
                        n += 1.0;
                    }
                }
            }
            sum.map(|x| x / f32::max(n, 1.0))
        };
        let (up, low, wide) = (p(13), p(14), far(p(78), p(308)).max(1.0));
        let gap = far(up, low);
        let inside = look(mid(up, low), gap * 0.3);
        let (l, r) = (look(p(205), wide * 0.1), look(p(425), wide * 0.1));
        let cheek = [0, 1, 2].map(|k| (l[k] + r[k]) / 2.0);
        let light = |c: [f32; 3]| (c[0] + c[1] + c[2]).max(0.01);
        Mouth { gap: gap / wide, light: light(inside) / light(cheek), red: inside[0] / light(inside) - cheek[0] / light(cheek) }
    }

    /// From points of the picture to millimetres. A wide lens draws things out at its edge, so the
    /// distance comes from the angle between the corners of the eyes, not from a length.
    fn pose(&self, r: Read) -> Option<Seen> {
        // The camera looks out of the screen: what is on its right is on the screen's left.
        let ray = |p: P| unit([-(p[0] - self.w / 2.0) / self.f, (p[1] - self.h / 2.0) / self.f, 1.0]);
        let (a, b, m) = (ray(r.corners[0]), ray(r.corners[1]), ray(r.mid));
        let wide = apart(a, b);
        let deep = r.dz / self.f * m[2];
        let dist = EYE_CORNERS / wide.hypot(deep);
        let (p, q) = (ray(r.pair[0]), ray(r.pair[1]));
        let half = deep * dist / 2.0 * apart(p, q) / wide;
        let line = unit([0, 1, 2].map(|i| p[i] * (dist + half) - q[i] * (dist - half)));
        let eye = m.map(|x| x * dist);
        (dist.is_finite() && eye[2] > 80.0).then_some(Seen { eye, line, open: r.open, mouth: r.mouth, size: r.d3 })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn nothing_there_is_no_face_and_no_crash() {
        let dir = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../ios/Web/third/face");
        let read = |n: &str| std::fs::read(dir.join(n)).unwrap();
        let mut f = Faces::open(&read("detector.tflite"), &read("landmarks.tflite")).unwrap();
        let grey = vec![90u8; 640 * 480 * 4];
        assert!((0..3).all(|_| f.look(&grey, 640, 480, 640 * 4, 110.0).is_none()));
        assert!(f.look(&grey, 640, 481, 640 * 4, 110.0).is_none());
        assert!(Faces::open(b"nothing", b"").is_err());
    }
}
