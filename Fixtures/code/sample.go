package main

import (
	"fmt"
	"strings"
)

// Proof is one pull of a page.
type Proof struct {
	Page  int
	Inked bool
}

func (p Proof) String() string {
	return fmt.Sprintf("page %d (inked: %t)", p.Page, p.Inked)
}

func main() {
	proofs := make([]Proof, 0, 4)
	for i := 1; i <= 4; i++ {
		proofs = append(proofs, Proof{Page: i, Inked: i%2 == 0})
	}
	fmt.Println(strings.Repeat("-", 20))
	for _, p := range proofs {
		fmt.Println(p)
	}
}
