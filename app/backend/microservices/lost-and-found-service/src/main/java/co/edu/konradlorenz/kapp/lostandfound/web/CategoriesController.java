package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.domain.Category;
import co.edu.konradlorenz.kapp.lostandfound.security.Member;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.CategoryDto;
import co.edu.konradlorenz.kapp.lostandfound.web.dto.CategoryListDto;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/lost-and-found")
@Member
public class CategoriesController {

    @GetMapping("/categories")
    public CategoryListDto list() {
        return new CategoryListDto(Category.all().stream()
                .map(c -> new CategoryDto(c.name(), c.displayName(), c.photoAllowed()))
                .toList());
    }
}
