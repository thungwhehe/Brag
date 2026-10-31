package com.example.Brag.common.security;

/**
 * Contract for an authenticated principal that exposes the persisted user id.
 * The authentication module should implement this interface on its JWT principal.
 */
public interface UserIdPrincipal {

    long userId();
}
