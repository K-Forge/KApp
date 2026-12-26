package co.edu.konradlorenz.kapp.common.security;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.lang.reflect.Method;
import org.springframework.core.annotation.AnnotatedElementUtils;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.access.expression.method.DefaultMethodSecurityExpressionHandler;
import org.springframework.security.access.expression.method.MethodSecurityExpressionHandler;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.authorization.AuthorizationDecision;
import org.springframework.security.authorization.method.PreAuthorizeAuthorizationManager;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.util.SimpleMethodInvocation;
import org.springframework.web.method.HandlerMethod;
import org.springframework.web.servlet.HandlerInterceptor;

/**
 * Asks a route's {@code @PreAuthorize} before Spring reads the request body.
 *
 * <p>Method security runs when the controller method is called, which is after its arguments have been bound
 * and validated. Someone without the role who sent a body that did not validate was therefore told 400, or 500
 * for a multipart upload with no file, and only a valid body reached the 403. What a caller learns about a
 * route they may not use should not depend on what they put in the body.
 *
 * <p>This does not copy any rule: it reads the expression from the annotation on the handler method (or its
 * class) and evaluates it with the same expression handler method security uses. The annotation stays where it
 * is, and still runs afterwards as a second barrier. An expression that names an argument ({@code #id}) or a
 * bean ({@code @bean}) cannot be answered before the arguments exist, so it is left to that second barrier.
 */
public final class AuthorizeBeforeBodyInterceptor implements HandlerInterceptor {

    private final PreAuthorizeAuthorizationManager manager = new PreAuthorizeAuthorizationManager();

    public AuthorizeBeforeBodyInterceptor(MethodSecurityExpressionHandler expressionHandler) {
        manager.setExpressionHandler(
                expressionHandler != null ? expressionHandler : new DefaultMethodSecurityExpressionHandler());
    }

    @Override
    public boolean preHandle(HttpServletRequest request, HttpServletResponse response, Object handler) {
        if (!(handler instanceof HandlerMethod handlerMethod)) {
            return true;
        }
        PreAuthorize rule = ruleOf(handlerMethod);
        if (rule == null || needsArguments(rule.value())) {
            return true;
        }
        Authentication authentication = SecurityContextHolder.getContext().getAuthentication();
        if (authentication == null) {
            // Nobody is signed in: the filter chain decides that, and the annotation still runs afterwards.
            return true;
        }
        Method method = handlerMethod.getMethod();
        AuthorizationDecision decision = manager.check(
                () -> authentication,
                new SimpleMethodInvocation(handlerMethod.getBean(), method));
        if (decision != null && !decision.isGranted()) {
            throw new AccessDeniedException("Access Denied");
        }
        return true;
    }

    private static PreAuthorize ruleOf(HandlerMethod handlerMethod) {
        PreAuthorize onMethod = AnnotatedElementUtils.findMergedAnnotation(handlerMethod.getMethod(), PreAuthorize.class);
        return onMethod != null
                ? onMethod
                : AnnotatedElementUtils.findMergedAnnotation(handlerMethod.getBeanType(), PreAuthorize.class);
    }

    private static boolean needsArguments(String expression) {
        return expression.contains("#") || expression.contains("@");
    }
}
