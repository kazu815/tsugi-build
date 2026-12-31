//! faces DETECTOR LANDMARKS FOV FILE.bgra W H [FILE W H]…: reads each picture six times, as a still scene.
use tsugi_shield::face::Faces;
fn main() {
    let a: Vec<String> = std::env::args().collect();
    let mut f = Faces::open(&std::fs::read(&a[1]).unwrap(), &std::fs::read(&a[2]).unwrap()).unwrap();
    let fov: f32 = a[3].parse().unwrap();
    for x in a[4..].chunks_exact(3) {
        let (p, w, h) = (std::fs::read(&x[0]).unwrap(), x[1].parse().unwrap(), x[2].parse::<usize>().unwrap());
        f.forget();
        let t = std::time::Instant::now();
        let mut found = Vec::new();
        for _ in 0..6 {
            found.push(f.look(&p, w, h, w * 4, fov));
        }
        let n = found.iter().flatten().count();
        match found.last().unwrap() {
            Some(s) => println!("{} {n} {:.1} {:.1} {:.1} {:.4} {:.4} {:.4} {:.3} {:.3} {:.3} {:.3} {:.0}", x[0], s.eye[0], s.eye[1], s.eye[2], s.line[0], s.line[1], s.line[2], s.open, s.mouth.gap, s.mouth.light, s.mouth.red, t.elapsed().as_millis() / 6),
            None => println!("{} {n} none {}", x[0], t.elapsed().as_millis() / 6),
        }
    }
}
