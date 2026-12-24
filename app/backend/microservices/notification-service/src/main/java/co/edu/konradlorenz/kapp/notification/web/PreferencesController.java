package co.edu.konradlorenz.kapp.notification.web;

import co.edu.konradlorenz.kapp.common.security.CurrentUser;
import co.edu.konradlorenz.kapp.notification.security.Member;
import co.edu.konradlorenz.kapp.notification.service.PreferenceService;
import co.edu.konradlorenz.kapp.notification.web.dto.PreferenceUpdateRequest;
import co.edu.konradlorenz.kapp.notification.web.dto.PreferencesDto;
import co.edu.konradlorenz.kapp.notification.web.dto.TopicPreferenceDto;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/notifications/me/preferences")
@Member
@Tag(name = "Preferences")
public class PreferencesController {

    private final PreferenceService preferences;

    public PreferencesController(PreferenceService preferences) {
        this.preferences = preferences;
    }

    @GetMapping
    public PreferencesDto list() {
        return preferences.list(CurrentUser.id());
    }

    @PutMapping("/{topic}")
    public TopicPreferenceDto set(@PathVariable String topic,
                                  @Valid @RequestBody PreferenceUpdateRequest body) {
        return preferences.set(CurrentUser.id(), topic, body.push());
    }
}
