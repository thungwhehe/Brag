package com.example.Brag.traffic;

import com.example.Brag.auth.security.JwtService;
import com.example.Brag.auth.security.SecurityConfig;
import com.example.Brag.auth.security.SecurityErrorWriter;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@WebMvcTest(TrafficController.class)
@Import({SecurityConfig.class, JwtService.class, SecurityErrorWriter.class})
class TrafficControllerTest {
    @Autowired MockMvc mvc;
    @Autowired JwtService jwt;
    @MockitoBean UserRepository users;
    @MockitoBean TrafficService traffic;

    @Test
    void requiresSessionAndDisablesCaching() throws Exception {
        String path="/api/v1/traffic/flow";
        String area="105.830,20.995,105.855,21.018";
        mvc.perform(get(path).param("bbox",area)).andExpect(status().isUnauthorized());
        verifyNoInteractions(traffic);
        var user=new User("fixture@example.com","hash","Khách","0900000000",Role.PASSENGER);
        user.setId(2L);
        when(users.findById(2L)).thenReturn(Optional.of(user));
        when(traffic.flow(2L,area)).thenReturn(Map.of("type","FeatureCollection","features",List.of()));
        mvc.perform(get(path).param("bbox",area).header("Authorization","Bearer "+jwt.issue(2L,Role.PASSENGER)))
                .andExpect(status().isOk()).andExpect(header().string("Cache-Control","no-store"))
                .andExpect(jsonPath("$.type").value("FeatureCollection"));
    }
}
