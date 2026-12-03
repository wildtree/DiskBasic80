//! z80asm <src.asm> <out.bin> [sym.txt]
//! Thin wrapper around emu-asm adding `include "file"` (relative to the including file).
use std::{env, fs, path::Path};

fn load(path: &Path, out: &mut String, depth: usize) -> Result<(), String> {
    if depth > 8 {
        return Err("include nesting too deep".into());
    }
    let src = fs::read_to_string(path).map_err(|e| format!("{}: {e}", path.display()))?;
    for line in src.lines() {
        let t = line.trim();
        let lower = t.to_ascii_lowercase();
        if lower.starts_with("include") {
            let rest = t[7..].trim();
            let name = rest.trim_matches('"');
            let p = path.parent().unwrap_or(Path::new(".")).join(name);
            out.push_str(&format!("; >>> {}\n", p.display()));
            load(&p, out, depth + 1)?;
            out.push_str("; <<<\n");
        } else {
            out.push_str(line);
            out.push('\n');
        }
    }
    Ok(())
}

fn main() {
    let a: Vec<String> = env::args().collect();
    if a.len() < 3 {
        eprintln!("usage: z80asm <src.asm> <out.bin> [sym.txt]");
        std::process::exit(2);
    }
    let mut src = String::new();
    if let Err(e) = load(Path::new(&a[1]), &mut src, 0) {
        eprintln!("{e}");
        std::process::exit(1);
    }
    match emu_asm::assemble(&src) {
        Ok(r) => {
            fs::write(&a[2], &r.bytes).unwrap();
            if a.len() > 3 {
                let mut v: Vec<_> = r.symbols.iter().collect();
                v.sort_by_key(|(k, v)| (**v, (*k).clone()));
                let s: String = v.iter().map(|(k, v)| format!("{:04X} {}\n", *v & 0xFFFF, k)).collect();
                fs::write(&a[3], s).unwrap();
            }
            println!("{}: org {:04X}h, {} bytes", a[1], r.origin, r.bytes.len());
        }
        Err(e) => {
            // map line number back: print the offending line context
            eprintln!("{}: {e}", a[1]);
            std::process::exit(1);
        }
    }
}
