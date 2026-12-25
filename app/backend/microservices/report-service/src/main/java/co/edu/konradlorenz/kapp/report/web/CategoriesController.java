package co.edu.konradlorenz.kapp.report.web;

import co.edu.konradlorenz.kapp.report.domain.Category;
import co.edu.konradlorenz.kapp.report.security.Member;
import co.edu.konradlorenz.kapp.report.web.dto.CategoryDto;
import co.edu.konradlorenz.kapp.report.web.dto.CategoryListDto;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/damage-reports")
@Member
public class CategoriesController {

    @GetMapping("/categories")
    public CategoryListDto list() {
        return new CategoryListDto(Category.all().stream()
                .map(c -> new CategoryDto(c.name(), c.displayName()))
                .toList());
    }
}
