package co.edu.konradlorenz.kapp.lostandfound.web.dto;

import java.time.Instant;

public record HandInCodeDto(String code, Instant expiresAt) {
}
