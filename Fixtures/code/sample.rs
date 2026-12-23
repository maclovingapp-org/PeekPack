use std::collections::HashMap;

/// Counts glyphs per weight.
#[derive(Debug, Default)]
pub struct Tally<'a> {
    counts: HashMap<&'a str, u32>,
}

impl<'a> Tally<'a> {
    pub fn add(&mut self, weight: &'a str) -> u32 {
        let entry = self.counts.entry(weight).or_insert(0);
        *entry += 1;
        *entry
    }
}

fn main() {
    let mut tally = Tally::default();
    for weight in ["Regular", "Bold", "Regular"] {
        tally.add(weight);
    }
    println!("{:?}", tally);
}
