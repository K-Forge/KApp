package co.edu.konradlorenz.kapp.common.security;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import java.util.List;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.authentication.TestingAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.bind.annotation.ControllerAdvice;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseBody;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

/**
 * Method security is not switched on here, on purpose: whatever answers 403 is the interceptor and nothing else,
 * so these tests cannot pass because the annotation did the work.
 */
class AuthorizeBeforeBodyInterceptorTest {

    record Body(@NotBlank String name) {}

    @RestController
    @RequestMapping("/t")
    static class Controller {
        @PostMapping("/admin")
        @PreAuthorize("hasRole('ADMIN')")
        String admin(@Valid @RequestBody Body body) {
            return "ok";
        }

        @PostMapping("/open")
        String open(@Valid @RequestBody Body body) {
            return "ok";
        }

        @PostMapping("/mine/{id}")
        @PreAuthorize("#id == authentication.name")
        String mine(@PathVariable String id, @Valid @RequestBody Body body) {
            return "ok";
        }
    }

    @ControllerAdvice
    static class Advice {
        @ExceptionHandler(AccessDeniedException.class)
        @ResponseStatus(HttpStatus.FORBIDDEN)
        @ResponseBody
        String denied() {
            return "denied";
        }
    }

    private MockMvc mvc;

    @BeforeEach
    void setUp() {
        mvc = MockMvcBuilders.standaloneSetup(new Controller())
                .setControllerAdvice(new Advice())
                .addInterceptors(new AuthorizeBeforeBodyInterceptor(null))
                .build();
    }

    @AfterEach
    void clear() {
        SecurityContextHolder.clearContext();
    }

    private static void signInWith(String... roles) {
        SecurityContextHolder.getContext().setAuthentication(new TestingAuthenticationToken("u1", "n", roles));
    }

    private int answerTo(String path, String json) throws Exception {
        return mvc.perform(post(path).contentType(MediaType.APPLICATION_JSON).content(json))
                .andReturn().getResponse().getStatus();
    }

    @Test
    @DisplayName("without the role the answer is 403 whatever the body says")
    void wrongRoleIsForbiddenWhateverTheBody() throws Exception {
        signInWith("ROLE_STUDENT");

        assertThat(answerTo("/t/admin", "{\"name\":\"x\"}")).isEqualTo(403);
        assertThat(answerTo("/t/admin", "{\"name\":\"\"}")).isEqualTo(403);
        assertThat(answerTo("/t/admin", "not json")).isEqualTo(403);
    }

    @Test
    @DisplayName("with the role a body that does not validate is still 400, and a valid one passes")
    void roleHolderGetsTheBodyChecked() throws Exception {
        signInWith("ROLE_ADMIN");

        assertThat(answerTo("/t/admin", "{\"name\":\"\"}")).isEqualTo(400);
        assertThat(answerTo("/t/admin", "{\"name\":\"x\"}")).isEqualTo(200);
    }

    @Test
    @DisplayName("a route with no rule, and a rule that needs its arguments, are left alone")
    void otherRoutesAreLeftAlone() throws Exception {
        signInWith("ROLE_STUDENT");

        assertThat(answerTo("/t/open", "{\"name\":\"x\"}")).isEqualTo(200);
        assertThat(answerTo("/t/mine/other", "{\"name\":\"x\"}")).isEqualTo(200);
    }
}
