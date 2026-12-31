//! net FILE.tflite INPUT.f32 OUT_PREFIX: runs a model once and writes what comes out; says how long it takes.
fn main() {
    let a: Vec<String> = std::env::args().collect();
    let mut n = tsugi_shield::net::Net::open(&std::fs::read(&a[1]).unwrap()).unwrap();
    let input: Vec<f32> = std::fs::read(&a[2]).unwrap().as_chunks::<4>().0.iter().map(|x| f32::from_le_bytes(*x)).collect();
    n.run(&input);
    let t = std::time::Instant::now();
    for _ in 0..10 { n.run(&input); }
    println!("{:?} each {:.1} ms", n.takes(), t.elapsed().as_secs_f64() * 100.0);
    for i in 0..a[4].parse().unwrap() {
        std::fs::write(format!("{}{i}", a[3]), n.out(i).iter().flat_map(|x| x.to_le_bytes()).collect::<Vec<_>>()).unwrap();
    }
}
