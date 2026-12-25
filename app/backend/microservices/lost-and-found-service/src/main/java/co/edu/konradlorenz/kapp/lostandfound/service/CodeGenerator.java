package co.edu.konradlorenz.kapp.lostandfound.service;

import org.springframework.stereotype.Component;

import java.security.SecureRandom;

/** Eight characters from an alphabet without lookalikes (no 0, O, 1, I or L), so a code can be read aloud. */
@Component
public class CodeGenerator {

    public static final String ALPHABET = "23456789ABCDEFGHJKMNPQRSTUVWXYZ";
    public static final int LENGTH = 8;

    private final SecureRandom random = new SecureRandom();

    public String next() {
        char[] out = new char[LENGTH];
        for (int i = 0; i < LENGTH; i++) {
            out[i] = ALPHABET.charAt(random.nextInt(ALPHABET.length()));
        }
        return new String(out);
    }
}
