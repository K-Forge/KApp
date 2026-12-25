package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.AbstractLostAndFoundTest;
import co.edu.konradlorenz.kapp.lostandfound.domain.CodeKind;
import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItemEvent;
import co.edu.konradlorenz.kapp.lostandfound.repository.ItemEventRepository;
import co.edu.konradlorenz.kapp.lostandfound.service.CodeService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.Mockito;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;

import java.time.Instant;
import java.time.temporal.ChronoUnit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

/** The object, its event and the spent code are one transaction: when the event cannot be written, none of them stays. */
class HandInAtomicityTest extends AbstractLostAndFoundTest {

    @MockitoSpyBean
    ItemEventRepository events;

    @Autowired
    CodeService codes;

    @BeforeEach
    void clean() {
        cleanData();
    }

    private int send(String code) throws Exception {
        String body = "{\"handInCode\":\"" + code + "\",\"categoryCode\":\"KEYS\","
                + "\"description\":\"Llavero azul con tres llaves.\",\"place\":{\"buildingCode\":\"EC\"},"
                + "\"foundAt\":\"" + Instant.now().minus(1, ChronoUnit.HOURS) + "\"}";
        return mockMvc.perform(post("/api/lost-and-found/items").contentType(MediaType.APPLICATION_JSON)
                .content(body).with(student(ANA))).andReturn().getResponse().getStatus();
    }

    @Test
    void whenTheEventFailsNeitherTheObjectNorTheSpendingStays() throws Exception {
        String code = codes.issue(CodeKind.HAND_IN, null, DESK).code();
        Mockito.doThrow(new IllegalStateException("the history is down")).when(events).insert(Mockito.any(StoredItemEvent.class));

        assertThat(send(code)).isEqualTo(500);
        assertThat(mongoTemplate.getCollection("items").countDocuments()).isZero();
        assertThat(mongoTemplate.getCollection("itemEvents").countDocuments()).isZero();

        Mockito.reset(events);
        assertThat(send(code)).as("the code was not lost with the failed attempt").isEqualTo(201);
        assertThat(mongoTemplate.getCollection("items").countDocuments()).isEqualTo(1);
        assertThat(mongoTemplate.getCollection("itemEvents").countDocuments()).isEqualTo(1);
    }
}
