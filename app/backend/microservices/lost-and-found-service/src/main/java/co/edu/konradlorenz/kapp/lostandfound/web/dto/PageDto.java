package co.edu.konradlorenz.kapp.lostandfound.web.dto;

import java.util.List;

/** One page of a list, newest first; {@code nextCursor} is null on the last one. */
public record PageDto<T>(List<T> items, String nextCursor) {
}
