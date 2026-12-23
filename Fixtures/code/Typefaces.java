package app.specimen;

import java.util.List;

/** Prints a list of typefaces. */
public final class Typefaces {
    private static final List<String> NAMES = List.of("Red Hat Text", "Red Hat Display");

    @Override
    public String toString() {
        return String.join(", ", NAMES);
    }

    public static void main(String[] args) {
        var faces = new Typefaces();
        System.out.println(faces + " (" + NAMES.size() + ")");
    }
}
