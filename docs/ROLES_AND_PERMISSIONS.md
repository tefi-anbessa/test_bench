# Roles and Permissions Guide

## Overview

This document outlines the role-based access control (RBAC) system implemented in the application.

The objective of the RBAC system is to provide a framework with which to control access to resources.

Refer to [DEVELOPER_NOTES](DEVELOPER_NOTES.md#application-structure) for an overview of the application structure. The RBAC system is largely built around the project model as the container for all resources. Users are required to select a "current project" to work on. They will only be able to select from projects where they have a role. Once the selection is made, resources will be made available in accordance with their permissions on that project. A cookie is provided (if enabled by the user's browser) to remember the selection between sign in sessions.

1. The first level of access control involves restricting the scope of collections for views to items in the current project.

1. The second level of access control involves restricting users from creating and editing resource content, unless they have been granted the required role for the resource. Required role is the same for create and edit actions in most cases.

1. The third level of access control involves restricting users from actioning workflow steps, unless they have been granted the designated role for the step.

## RBAC Architecture

The application's resources fall into a number of categories for implementation of the RBAC system.

1. System resources.

   High level resources such as the Role model, the User model, and the Project model must define their roles and responsibilities individually.

   There are a small number of other system wide resources that have their own individual access control, including colour swatches and software source titles.

1. Project resources.

   Resources scoped to projects use a common project resources permissions policy.

1. Discipline resources.

   Resources scoped to disciplines use a common discipline resources permissions policy. Resources may belong to subsidiary resources, but permissions will depend on the parent discipline.

## Roles

The application RBAC system uses the [rolify gem](https://github.com/RolifyCommunity/rolify/wiki/Usage) for role management.

### Constraints

To avoid proliferation of ad hoc roles and rules which may lead to confusion, the RBAC is tightly controlled. Role names cannot be assigned by users: the available role names in the application are constrained by a constant hash built from [role.yml](../config/constants/role.yml). Translation of role names and descriptions is provided in `config/locales/core/xx/xx.rolify.yml` where `xx` is the locale code. Assignment of a role name other than those permitted in the constant set up will result in a permissions error. Details are in the implementation section.

### Required Role

- Implementation uses the concept of a required role for content modification actions on any given resource.
- Required roles are defined by the model class as a class method.
- For most discipline scoped design resources, the required role is `:designer`, and this is inherited from the module's Base class.
- Catalog type models need to override the base class with their required role, typically `:custodian`.
- For cross discipline catalog type resources, the required role is `:data_controller`.

### Hierarchy

#### Global Roles

Global roles are provided for system administration purposes. Users with global roles are considered to "have a project role" for all projects. These roles collectively are referred to in this document as global admin roles.

1. **App Owner**
   - Permission for all controller actions, including destroy.
   - Can assign any available role to any user, including :admin and other :app_owner roles.

1. **Admin**
   - Permission for all controller actions, including destroy.
   - Can assign any available role to any user, except :admin, :project_admin, and :app_owner roles.

#### Resource Wide Roles

- The RBAC system caters for resource wide roles, but none have been implemented to date.
- A resource wide role would give a user access to all instances of a resource, which would cross project boundaries.

#### Project Instance Roles

- Project teams should be self managed as far as is practicable. Global admins create a project and assign a user with the :project_manager role, who then assigns the necessary roles for completing the project.
- If a project is large, it may not want to depend on the global admins for record deletion and other system maintenance tasks, so can have a :project_admin role assigned.
- Permissions for cross discipline resources are managed through the project resource. Content modification actions require the user to have the :data_controller role scoped to the project instance.

1. **Project Manager**
   - The `:project_manager` role can only be granted by a global admin.
   - A user with `:project_manager` role has control over the assigned project, and can modify project details and settings.
   - A project manager can grant and revoke other permitted roles to users for the assigned project, with the exception of the `:project_manager` and `:project_admin` roles.

1. **Project Administrator**
   - The `:project_admin` role can only be granted by an `:app_owner` role.
   - A user with `:project_admin` role has permission for all controller actions, including destroy, for records belonging to the project.
   - The `:project_admin` role does not give permission to grant or revoke other roles.

1. **Team Member**
   - A user with `:team_member` role can view project content and can raise change requests.

1. **Data Controller**
   - The `:data_controller` role can manage cross discipline catalog data such as locations, document types, etc.

#### Discipline Instance Roles

- Disciplines belong to a project, so a role scoped to a discipline is effectively also scoped to the project.

1. **Functional Roles**
   - The primary functional role for engineering design is `:designer`.
   - Additional roles are used for workflow approval: `:checker`, `:approver`.
   - The role `:custodian` is required for catalog type models, e.g. CableTypes.
   - [TODO] The primary functional role for maintenance is `:technician`.
   - [TODO] An additional role for maintenance is `:verifier`.
   - These last two are seeds for the later maintenance module, not yet implemented - expect them to be built out when that development starts.

### Role Assignment

#### New Users

- New users are created without any roles by default.
- A global admin or project manager must explicitly assign appropriate roles to each new user.

#### User Interface

- The user interface for granting and revoking global and resource wide roles is the new roles form, available from the roles index if authorised.
- The form is only accessible to global admins.
- The user interface for project and discipline specific roles is a sub-form on the resource edit page, present only if the user has the required permissions to grant or revoke roles on that project or discipline.

## Permissions and Scopes

The application RBAC system uses the [pundit gem](https://github.com/varvet/pundit) for permissions and scopes.

### Policies

- Pundit uses policy objects.
- Policies use inheritance and abstraction to share common permission logic.
  - Tagable resources don't have policies, they use their associated tag policy.
  - Project scoped resources inherit from the project resource policy, and discipline scoped resources inherit from the discipline resource policy.
- Policies provide a boolean permission for each action in a resource's controller.
- Policies also provide a Pundit Scope object which enables restricting the list of resource instances available to a user.
- Conventionally, pundit policies use the signed in user (current user) and either the resource class, or the resource instance being managed to determine permissions.
- This application has extended pundit to include the current project as a context for permissions and scopes.
  - A Pundit Scope is used to limit visibility of records to only include those that belong to the current project.
  - Permissions are checked to ensure that user has the required role scoped to the current project before allowing action.
  - Index and show actions are generally available to a user with any role on the current project.
  - Content modification actions (#new/#create and #edit/#update) are usually available only to users with the required role scoped to the current project.
- This application extends most resource controllers to include the non-standard actions #import, #export and #copy. Policies should always provide a method for every action in the associated controller.
  - The #import action requires a content modification role in the current project.
  - The #export action requires only an index role in the current project - it's read-only and exports what the index already shows.
  - The #copy action is split into two policy methods: `copy?`, the destination side, requires a content modification role in the current project, where the object will be created - the same check as #import. `copy_from?`, the source side, requires a show role in the source object, which may be in another project where the user has a role (the one deliberate exception to the current project boundary described below).
- Models that have role assignments attached (Project, Discipline) are delegated by the Roles controller to manage granting and revoking of their instance linked roles. Their policies require the additional `grant_role?` and `revoke_role?` methods.

#### Destroy Action Rules

- The application uses a revision tracking system for most data.
- Deletion of data is restricted to admins, and is only to be used for database repairs or similar, to otherwise preserve the data history.
- Only `app_owner` can destroy projects due to the significant impact of this action.
- **Exception for Roles**:
  - Although internally treated as a resource, with rolify roles and a pundit policy, the Role model itself is integral to the working of the rolify gem, therefore core to the machinery of the RBAC and is not considered a normal user-accessible resource.
  - Roles are destroyed when the last user with the role is revoked, there is no history tracking. This is an internal function of the rolify gem (configurable in the gem's [initializer](../config/initializers/rolify.rb)).
  - Role destruction permissions are resource-specific.

## Permissions Details

This section lists the reasoning for the RBAC implementation for each of the main elements of the application. A matrix of roles and permissions is provided for each resource or group of resources with similar permissions.

As well as the checks in the matrices, policies also check that the action does not breach the current project boundary. Policies will deny actions that would affect resources outside of the current project.

### Terminology

- The terminology used in this document does not necessarily agree exactly with the code implementation. [TODO: align code and document terminology where practical - not a hard requirement, but worth doing where it's cheap.]
- Because they mostly have the same permissions, global admin roles (:app_owner and :admin) and :project_admin role are grouped together in the matrices under the column "Admin", unless there are permissions differences (such as for the Role model).
- "Team member" is used in the matrices to mean any user with any project role, with the exception of users who may have more specific permissions in other columns. This is not the same as a user with a :team_member role.
- "Accredited user" is used in the matrices to include any user with a required role specific to the action in that row. The same term is used in code to include **any** user with permission for the action, i.e. including the admin roles.
- "Scope" has two distinct meanings in this document. A **Pundit Scope** is the object that restricts which records a user can see in a listing, for the current project. A role's own scope is the project or discipline instance that role is granted on (e.g. `:designer` scoped to a discipline) - a separate concept, identified by the surrounding phrase ("role scoped to...") rather than by the term "Pundit Scope". Where a model's section discusses both (e.g. DocType and Document Models), each sentence's phrasing makes clear which is meant.

### Permissions and Scope for Role Model

- Permissions for the role model are a special case, because they control assignment of other permissions.
- User with :app_owner role is effectively a super admin, and can grant any role to any user, access all view and model resources and complete any task. This would typically be someone who has access to console commands, such as a developer or sysadmin. This role should be used with care for security, and limited to a core of trusted systems personnel.
- Only a user with :app_owner role can grant other admin roles :app_owner, :admin and :project_admin.
- Users with :admin role can access all views and model resources and complete any task.
- The :admin role does not give permission to grant :app_owner and :admin roles, but does give permission to grant other permitted roles including :project_manager. This role should also be used with care for security.
- User with :project_manager role can grant roles to users, specific to their own project.
- User with :project_admin roles cannot grant roles.
- Pundit Scope for admin and app_owner roles includes all roles.
- Pundit Scope for other users includes all of their own roles, plus all roles linked to the current project.
- The role policy checks that roles are valid for the resource type when granting roles. This raises forbidden error rather than getting a validation error, which would allow the user to continue. This check is not applied on revoking roles, allowing admins to remove invalid roles that may have occurred.

### Permission Matrix for Role Model

| Action                                   | App Owner | Admin | Project Manager | Project Admin | Team Member |
|------------------------------------------|-----------|-------|-----------------|---------------|-------------|
| View global and resource roles           | ✓         | ✓     | ✓               | ✓             | x           |
| Grant/revoke global :app_owner role      | ✓         | x     | x               | x             | x           |
| Grant/revoke global :admin role          | ✓         | x     | x               | x             | x           |
| Grant/revoke other global, resource roles| ✓         | ✓     | x               | x             | x           |
| View resource specific roles             | ✓         | ✓     | ✓               | ✓             | ✓           |
| Grant/revoke :project_manager role       | ✓         | ✓     | x               | x             | x           |
| Grant/revoke :project_admin role         | ✓         | x     | x               | x             | x           |
| Grant/revoke project instance roles      | ✓         | ✓     | ✓               | x             | x           |
| Grant/revoke discipline instance roles   | ✓         | ✓     | ✓               | x             | x           |

### Permissions and Scope for Project Model

The Project model is a "walled garden" in the application. For the most part, users are only working on one project (current_project) at any time. Some roles assigned to users are scoped to a project instance.

- Only a user with :admin or :app_owner role can create a new project.
- Only a user with :app_owner role can delete a project, because this would result in destruction of all subsidiary data history.
- A user with :project_manager or :project_admin role can edit the project title, description, and metrics for the project instance where the role is held.
- Pundit Scope for the Project model includes all projects for which the user has any role. This is used in listing available projects for current project selection, and for #copy actions.

### Permission Matrix for Project Model

| Action                         | Global admin | Project admin | Project Manager | Team Member |
|--------------------------------|--------------|---------------|-----------------|-------------|
| View Project                   | ✓            | ✓             | ✓               | ✓           |
| Create Project                 | ✓            | x             | x               | x           |
| Edit Project                   | ✓            | ✓             | ✓               | x           |
| Delete Project                 | ✓            | x             | x               | x           |

### Permissions and Scope for Discipline Model

The disciplines model is used to categorize tags, documents, etc. Disciplines belong to a project, which enables all child objects to determine their scope. Disciplines generally correspond to software modules within the application.

- Disciplines are created by the system at project creation, according to the user's selections.
- More disciplines can only be created by admins.
- A user with :project_manager role can edit disciplines for their project.
- Admins have full access to disciplines.
- Pundit Scope for the discipline model includes all disciplines for the current project.

### Permission Matrix for Discipline Model

| Action             | Admins | Project Manager |   Team Member  |
|--------------------|--------|-----------------|----------------|
| View Disciplines   | ✓      | ✓               | ✓              |
| Create Disciplines | ✓      | x               | x              |
| Edit Disciplines   | ✓      | ✓               | x              |
| Delete Disciplines | ✓      | x               | x              |

### Permissions and Scope for Tag Model

Tags are the building blocks for engineering elements data. Ultimately, most tags will be linked to a tagable resource, but this is not a requirement.

- Tags belong to a discipline, which in turn determines their project association.
- Tags are shallow nested under discipline in routes, so discipline must be provided for #index, #new and #create actions.
- Admins have full access to tags.
- Only a user with an admin role can delete a tag, because this would result in destruction of all associated tag data history.
- The required role for content modification of tags is `:designer` scoped to the tag's discipline.
- Users with any role on the current project can view tag details.
- Pundit Scope for the tag model includes all tags belonging to the current project.

### Permission Matrix for Tag Model

| Action                         | Admins | Accredited User | Team Member |
|--------------------------------|--------|-----------------|-------------|
| View Tag                       | ✓      | ✓               | ✓           |
| Create Tag                     | ✓      | ✓               | x           |
| Edit Tag                       | ✓      | ✓               | x           |
| Delete Tag                     | ✓      | x               | x           |

### Permissions and Scope for Location Model

Locations are a project-wide reference list of physical locations (e.g. plant areas), each classified by exposure and corrosivity, used to classify the environment equipment is installed in. This is catalog/reference data in the same spirit as DocType and SourceFormat, not day-to-day engineering content like a tagable resource or a Document - so it uses the narrower `:data_controller` role rather than a generic project role.

- Locations belong directly to a project.
- The required role for content modification of locations is `:data_controller`, scoped to the project.
- Project admins and global admins have full access to location resources.
- Pundit Scope for the location model includes all locations belonging to the current project.

### Permission Matrix for Location Model

| Action           | Admins | Accredited User | Team Member |
|------------------|--------|----------------------|-------------|
| View Location    | ✓      | ✓                    | ✓           |
| Create Location  | ✓      | ✓                    | x           |
| Edit Location    | ✓      | ✓                    | x           |
| Delete Location  | ✓      | x                    | x           |

## Permissions for Tagable Models

Tagable models are the database equivalent to datasheets for engineering elements. Each element is linked to a tag. The tag's discipline corresponds to the module containing the tagable model.

- Tagable resources belong to a tag, and the tag's discipline association determines their project association.
- Permissions and Pundit Scope for tagables are delegated from the tag.

### Permission Matrix for Tagable Models

| Action                         | Admins | Accredited User | Team Member |
|--------------------------------|--------|-----------------|-------------|
| View Resource                  | ✓      | ✓               | ✓           |
| Create Resource                | ✓      | ✓               | x           |
| Edit Resource                  | ✓      | ✓               | x           |
| Delete Resource                | ✓      | x               | x           |

### Permission for DocTypes Model

The DocTypes model provides a list of available document types for each discipline. The doc_type association of a document determines its workflow.

- DocTypes belong to a discipline, which determines their project association.
- The required role for content modification of doc_types is `:data_controller`.
- When the user has the `:data_controller` role scoped to project, they can show the index for the whole project, and they have content modification permission for all doc_types in the project.
- When the user has the `:data_controller` role scoped to discipline, they can show the index only for the discipline, and they have content modification permission only for doc_types in the discipline.
- Global admins and project admins have full access to doc_type resources.
- Pundit Scope for the doc_type model includes all doc_types belonging to the current project. In practice, doc_types are usually scoped to discipline.

### Permission Matrix for DocTypes Model

| Action                         | Admins | Accredited User | Team Member |
|--------------------------------|--------|-----------------|-------------|
| View DocType                   | ✓      | ✓               | ✓           |
| Create DocType                 | ✓      | ✓               | x           |
| Edit DocType                   | ✓      | ✓               | x           |
| Delete DocType                 | ✓      | x               | x           |

### Permission for Document Model

The Document model provides the document register for the project.

- Documents belong to a doc_type, which provides their discipline, and in turn determines their project association.
- The required role for content modification of documents is `:designer` scoped to the document's discipline.
- Documents are shallow nested under discipline in routes, so discipline must be provided for #index, #new and #create actions.
- Admins have full access to document resources.
- Only a user with an admin role can delete a document, because this would result in destruction of associated data history.
- Users with any role on the current project can view document details.
- Pundit Scope for the document model includes all documents belonging to the current project, but in practice the index view will be scoped to the discipline.

### Permission Matrix for Document Model

| Action                         | Admins | Accredited User | Team Member |
|--------------------------------|--------|-----------------|-------------|
| View Document                  | ✓      | ✓               | ✓           |
| Create Document                | ✓      | ✓               | x           |
| Edit Document                  | ✓      | ✓               | x           |
| Delete Document                | ✓      | x               | x           |

### Permission for Issue Model

The Issue model records a document's progress through the review/compliance
workflow for a particular milestone (see [Permission for Workflow and
ComplianceStrategy Models](#permission-for-workflow-and-compliancestrategy-models)).
Creating and editing the issue record itself is determined by the pundit policy; permissions for workflow transitions are determined not by policy but by workflow methods (still using rolify roles), resolved per stage rather than fixed for the model.

- Issues belong to a document, which provides their discipline (through the
  document's doc_type), and in turn determines their project association.
- The required role for content modification of the issue record itself
  (its `reason`, `source_format`, `compliance_strategy_step`, etc.) is
  `:designer` scoped to the issue's discipline, matching every other
  non-catalog discipline resource.
- Which `ComplianceStrategy`/milestone/`Workflow` governs an issue is
  resolved through its document's `doc_type`, not chosen freely by the
  creator; the issue's starting `current_stage` is that workflow's initial
  stage.
- An issue may instead be pointed at a specific project-owned `Workflow`
  variant (see [Permission for Workflow and ComplianceStrategy
  Models](#permission-for-workflow-and-compliancestrategy-models)) rather
  than the milestone's standard one - a per-issue override, not a catalog
  change. Only `:data_controller` or `:project_admin` (or a global admin)
  may set or change this override; an ordinary `:designer` creating or
  editing a routine issue has no access to it at all and simply gets
  whatever the chain resolves to. The override is locked as soon as the
  issue has actually started progressing (its first transition has fired).
  This is required because `current_stage` may not even exist in a different graph once stages have been visited.
- Progressing an issue - firing one of the transitions available from its
  `current_stage` - is authorized independently of the issue's own
  `:designer` role; see [Permissions for Workflow
  Transitions](#permissions-for-workflow-transitions) for how this is
  resolved.
- Admins have full access to issue resources.
- Users with any role on the current project can view issue details,
  including its transition history.
- Pundit Scope for the issue model includes all issues belonging to the
  current project.

### Permission Matrix for Issue Model

| Action                              | Admins | Accredited User                                      | Team Member |
|-------------------------------------|--------|------------------------------------------------------|-------------|
| View Issue                          | ✓      | ✓                                                    | ✓           |
| Create Issue                        | ✓      | ✓                                                    | x           |
| Edit Issue                          | ✓      | ✓                                                    | x           |
| Delete Issue                        | ✓      | x                                                    | x           |
| Set the per-issue workflow override | ✓      | data_controller / project_admin only (not :designer) | x           |
| Fire a workflow transition          | ✓      | only if holding that stage's own required role (see [Permissions for Workflow Transitions](#permissions-for-workflow-transitions)) | x           |

## Permissions for System Resources

System resources are system wide, with no project association of their own.

### Permission for Swatches Model

The Swatches model provides the application's colour theme system - sets of colours associated with disciplines, projects, or the app-wide default. As a system wide list, it is controlled entirely by global admins.

- Swatches have no project association.
- Only global admins (:admin, :app_owner) can create or edit a swatch.
- Only :app_owner can delete a swatch - stricter than most destroy rules elsewhere, which also allow :admin.
- Any signed-in user can view swatches.
- Pundit Scope for swatches includes all records.

### Permission Matrix for Swatches Model

| Action                         | App Owner | Admin | Team Member |
|--------------------------------|-----------|-------|-------------|
| View Swatch                    | ✓         | ✓     | ✓           |
| Create Swatch                  | ✓         | ✓     | x           |
| Edit Swatch                    | ✓         | ✓     | x           |
| Delete Swatch                  | ✓         | x     | x           |

### Permission for SourceFormats Model

The SourceFormats model provides a list of available software source formats. This is a system wide list, so is primarily controlled by global admins. However, as it is not critical data, individual projects are allowed to contribute to the list. Any user with a `:data_controller` role can create entries, but not edit or delete (as these actions could affect other projects using the same entries).

- Source formats have no project association.
- The required role for source_formats is `:data_controller` scoped to any project.
- Global admins have full access to source_format resources.
- Only global admins can delete a source_format - project admins are excluded here, unlike most project resources, because source formats aren't scoped to any single project.
- Pundit Scope for source_formats includes all records.

### Permission Matrix for SourceFormats Model

| Action                         | Global Admin | Project Admin | Accredited User | Team Member |
|--------------------------------|--------------|---------------|-----------------|-------------|
| View SourceFormat              | ✓            | ✓             | ✓               | ✓           |
| Create SourceFormat            | ✓            | x             | ✓               | x           |
| Edit SourceFormat              | ✓            | x             | x               | x           |
| Delete SourceFormat            | ✓            | x             | x               | x           |

### Permission for Workflow and ComplianceStrategy Models

The Workflow and ComplianceStrategy models form the catalog that drive
issue progression (see [Permission for Issue Model](#permission-for-issue-model)) and change management progression.
A `Workflow` defines a graph of stages and transitions that must be passed to complete an issue or change. A `ComplianceStrategy` defines an ordered sequence of milestones, each naming the `Workflow` that governs reaching it. Milestones generally invoke workflows with increasing oversight as the issue or change progresses to implementation. This system directly controls which role is required to complete each step. Being shared by all projects, it can only be modified by global admins. To provide projects with flexibility, they can clone and adapt workflows, which become project owned workflows, tables separately below.

The permissions described here are implemented by the pundit policy, and only relate to building the system itself, not its operation. Workflow transition permissions are set by the workflow itself, and implemented by the workflow module, not by any pundit policy - see [Permissions for Workflow Transitions](#permissions-for-workflow-transitions).

- Both models are system wide resources with no fixed project association:
  a `ComplianceStrategy` never belongs to a project; a `Workflow` normally
  doesn't either (`project_id` is nil), representing the shared standard
  definition.
- Only global admins (`:admin`, `:app_owner`) may create, edit, or delete a
  global (project-less) `Workflow`, any `ComplianceStrategy`, or either's
  nested stages, transitions, or steps.
- A project may need a workflow that deviates from the standard graph (for
  example, a cross-discipline interface review needing sign-off from
  a subset of disciplines). Rather than editing the shared standard,
  `:project_admin` or `:data_controller` (scoped to that project) may
  **clone** a global `Workflow` into a project-owned copy (the
  `clone_to_project` action), then freely edit that copy's own stages and
  transitions. The clone gets its own, project-unique `code` - it does not
  automatically replace the standard workflow anywhere. It simply becomes
  available in the project's catalog, and only ever takes effect where a
  `:data_controller`/`:project_admin` explicitly picks it as one specific
  issue's workflow override (see [Permission for Issue
  Model](#permission-for-issue-model)).
- `ComplianceStrategy` has no cloning mechanism like - it is never project-owned,
  so project roles have view-only access to it and its steps, with no path
  to content modification at any tier.
- A `Workflow::Stage` and `Workflow::Transition`'s content-modification
  permissions follow their parent `Workflow`: global admin only while the
  workflow is global; `:project_admin`/`:data_controller` scoped to the
  owning project once the workflow has been cloned.
- Any signed-in user may view the catalog (index/show) - needed to select a
  milestone or workflow when configuring other records.
- Pundit Scope for both models includes all records - there's no project
  boundary to restrict visibility to.

### Permission Matrix for Workflow and ComplianceStrategy Models

| Action                                         | Global Admin | Project Admin / Data Controller (own project) | Team Member |
|------------------------------------------------|--------------|-----------------------------------------------|-------------|
| View Workflow / ComplianceStrategy             | ✓            | ✓                                             | ✓           |
| Create global Workflow / ComplianceStrategy    | ✓            | x                                             | x           |
| Clone a global Workflow into own project       | ✓            | ✓                                             | x           |
| Edit/Delete global Workflow                    | ✓            | x                                             | x           |
| Edit/Delete project-owned (cloned) Workflow    | ✓            | ✓ (own project only)                          | x           |
| Edit/Delete ComplianceStrategy (always global) | ✓            | x                                             | x           |

### Permissions for Change Management Models

The ChangeManagement module tracks and manages changes on a project.

- Requests belong to a project.
- Proposals and orders have a one to one association with the initiating request, which determines their project association.
- Any team member may initiate a change request on a project, there is no required role.
- Only project managers and admins can initiate CPs and COs.
- A Proposal has its own `belongs_to :discipline` - the lead discipline
  assigned to develop it. An Order inherits its discipline from its
  originating Proposal rather than carrying its own independent field.
- Users with the `:designer` role scoped to the lead discipline can edit
  (but not initiate) CPs and COs.
- Admins have full access to all change control resources.
- Pundit Scope for all change_management models is the current project.
- The matrix describes permissions for CRUD actions on the resources; progressing a Request, Proposal, or Order through its workflow is authorized separately - see [Permissions for Workflow Transitions](#permissions-for-workflow-transitions).

### Permission Matrix for ChangeManagement Models

| Action                                                | Admins | Project Manager                                | Accredited User                                | Team Member |
| ----------------------------------------------------- | ------ | ---------------------------------------------- | ---------------------------------------------- | ----------- |
| View Request                                          | ✓      | ✓                                              | ✓                                              | ✓           |
| Create Request                                        | ✓      | ✓                                              | ✓                                              | ✓           |
| Edit Request                                          | ✓      | ✓                                              | ✓                                              | ✓           |
| Delete Request                                        | ✓      | x                                              | x                                              | x           |
| View Proposal                                         | ✓      | ✓                                              | ✓                                              | ✓           |
| Create Proposal                                       | ✓      | ✓                                              | x                                              | x           |
| Edit Proposal                                         | ✓      | ✓                                              | ✓                                              | x           |
| Delete Proposal                                       | ✓      | x                                              | x                                              | x           |
| View Order                                            | ✓      | ✓                                              | ✓                                              | ✓           |
| Create Order                                          | ✓      | ✓                                              | x                                              | x           |
| Edit Order                                            | ✓      | ✓                                              | ✓                                              | x           |
| Delete Order                                          | ✓      | x                                              | x                                              | x           |
| Fire a workflow transition (Request, Proposal, Order) | ✓      | only if holding that stage's own required role | only if holding that stage's own required role | x           |

### Permissions for Workflow Transitions

Progressing an issuable through its assigned `Workflow` is authorized
independently of the issuable's own policy controlled content-modification permissions. This is the third level of access control named in
the [Overview](#overview).

- Each `Workflow::Stage` names its own `required_role`, optionally
  pinned to a specific discipline via `discipline_code` (falling back to
  the issuable's own discipline if unset, or if the pinned discipline
  doesn't exist in the current project).
- A user may fire a transition leaving an issuable's current stage only
  if they hold that stage's required role, scoped to the resolved
  discipline - or if they're an admin. This is enforced by
  `Workflows::TransitionPolicy#perform?` against the transition's
  `from_stage`, not by any resource's own policy - a user can hold no
  content-modification role on the record at all and still be the one
  who fires its transitions, if they hold the stage's role, or
  conversely be fully accredited to edit the record and still be unable
  to fire a transition whose stage names a role they don't hold.
- Admins have full access, including firing any transition regardless of
  role.
- For an Issue, the sequence of stages will typically require `:designer`,
  `:checker`, and `:approver` scoped to the issue's discipline, as the
  milestone's workflow dictates (see [Permission for Issue
  Model](#permission-for-issue-model)).
- For a Change Management Request, Proposal, or Order, the stage's required role is
  typically `:project_manager` or a discipline-scoped approval role, as
  the change workflow dictates (see [Permissions for Change Management
  Models](#permissions-for-change-management-models)).

### Graphs of Workflow Transition Permissions

Each graph below is one of the workflows currently seeded (see
`db/seeds/compliance_strategies.rb` and `db/seeds/change_management.rb`).
A node's bracketed role is that stage's `required_role` - the role
needed to fire any of its outgoing transitions (see [Permissions for
Workflow Transitions](#permissions-for-workflow-transitions)). A
terminal stage (no outgoing transitions) has no role shown, since
nothing can be fired from it. Admins and project admins can always fire
any transition regardless of role - omitted from every graph for
clarity, not a gap in these diagrams.

#### Issue

Every standard seeded Issue workflow is presented here in graphical form.

##### Issue: Simple Review

The simplest of several seeded Issue workflows - ISO 19650/EPC
compliance strategies chain multiple workflows like this one together,
with more stages in between.

```mermaid
graph LR
    Draft["Draft (:designer)"] -->|Submit| Checking["Checking (:checker)"]
    Checking -->|Check| Issued["Issued"]
    Checking -->|Return| Draft
```

##### Issue: Formal Approval

```mermaid
graph LR
    Draft["Draft (:designer)"] -->|Submit| Checking["Checking (:checker)"]
    Checking -->|Return| Draft
    Checking -->|Check| Approval["Lead Engineer Approval (:approver)"]
    Approval -->|Return| Draft
    Approval -->|Approve| Issued["Stage Approved"]
```

##### Issue: Client Review

```mermaid
graph LR
    Draft["Draft (:designer)"] -->|Submit| Checking["Checking (:checker)"]
    Checking -->|Return| Draft
    Checking -->|Check| Approval["Approval (:approver)"]
    Approval -->|Return| Draft
    Approval -->|Approve| ClientReview["Client Review (:client)"]
    ClientReview -->|Return| Draft
    ClientReview -->|Approve| Issued["Issued"]
```

##### Issue: Coordination Check

```mermaid
graph LR
    Draft["Draft (:designer)"] -->|Submit| Coordinated["Coordinated"]
```

##### Issue: Construction Issue

```mermaid
graph LR
    Draft["Draft (:designer)"] -->|Submit| Checking["Checking (:checker)"]
    Checking -->|Return| Draft
    Checking -->|Check| Approval["Approval (:approver)"]
    Approval -->|Return| Draft
    Approval -->|Approve| Issued["Issued for Construction"]
```

##### Issue: As-Built Capture

```mermaid
graph LR
    Draft["Draft (:designer)"] -->|Submit| Verified["Verified (:checker)"]
```

#### Change Management

The change management workflows are fixed and cannot be modified by projects.

##### Change Request

```mermaid
graph LR
    Create["Create (any project role)"] --> Pending
    Pending["Pending (:project_manager)"] -->|Approve| RaiseProposal["Raise Proposal"]
    Pending -->|Reject and close| Rejected["Rejected"]
```

##### Change Proposal

```mermaid
graph LR
    Develop["Develop (:designer)"] -->|Submit| Submitted["Submitted (:project_manager)"]
    Submitted -->|Approve| RaiseOrder["Raise Order"]
    Submitted -->|Request Revision| Develop
    Submitted -->|Reject and close| Rejected["Rejected"]
```

##### Change Order

```mermaid
graph LR
    Design["Design (:designer)"] -->|Submit| Submitted["Submitted (:checker)"]
    Submitted --> |Request Revision| Design
    Submitted --> |Check| Approval["Approval (:approver)"]
    Approval --> |Request Revision| Design
    Approval --> |Approve| Issued["Issued"]
    Approval -->|Cancel and close| Cancelled["Cancelled"]
```

## Implementation Guidance

- Read the gem documentation for [rolify](https://github.com/RolifyCommunity/rolify) and [pundit](https://github.com/varvet/pundit) to understand them.

### Rolify

- Most resources will reference the existing roles on the Project or Discipline models. Carefully consider the implications of adding roles to any other models, as they won't necessarily respect the project "walled garden" concept.
- To control access to any new resource:
  - add "resourcify" to the model class.
  - add entries in the constants file [role.yml](config/constants/role.yml) to specify the new resource and its allowed roles.
  - add grant_role? and revoke_role? methods to the model's policy, as the role policy delegates these methods.
  - Update all config/locales/core/xx/xx.rolify.yml files to reflect any new or changed role names.
- Methods for listing valid roles of different types, and for checking role validity for a resource are provided in the Role class.

### Pundit

- When adding a new resource using the app's scaffold generator, a new pundit policy and policy test file are automatically created.
- When adding a new resource using the app's tagable generator, no policy is required. Tagables use a single abstracted controller and policy which references the tag policy.
- Pundit policies determine access to controller actions based on the logged in user, the role/s assigned to the user, the resource instance or class, and the current project.
- Note that including the current project in the pundit context is not rails/pundit convention, it is an extension for this application.

### Policy Architecture

The preferred architecture for policies is to use inheritance to push shared logic up into base classes. Individual resources will inherit from those base classes and only implement what's genuinely particular to them.

Note that in this section, "accredited user" refers to users with permissions for content modification actions: #new, #create, #edit, #update.

#### Application Policy

The `ApplicationPolicy` is the base class for all policies. It provides common methods and logic for all policies.

- It implements the mechanics of current project context, making it available to pundit scopes and policies.
- It provides the method user_has_project_role?(project) for both Scope and Policy classes.
- It defaults all controller actions except #destroy as false, as the safe fallback.
- It defines the #destroy action as admin only, as this logic is used repeatedly throughout the RBAC system.

#### System Resources

System resources by definition don't belong to any other model. They don't follow patterns that can be abstracted. They each have a bespoke policy that inherits only from `ApplicationPolicy`.

- Examples of system resources are the core models Project, User, and Role; and others such as Swatch and SourceFormat shared resources. Use their policies for guidance.
- The scaffold generator can build system resources by using the `--nesting=none` option. The generator writes a template only (stub overrides to fill in), which must be manually completed as part of the build.

#### Project Resources

Project resources belong directly to a project, and cross all the project's disciplines.

- An example of a project resource is `ChangeManagement::Request`.
- The scaffold generator can build project resources by using the `--nesting=project` option.
- Policies inherit from [ProjectResourcePolicy](../app/policies/project_resource_policy.rb).
- A resource's own policy needs to implement `user_is_accredited?(record)` - which role, and on what, counts as accredited for this resource.
- Exception: Discipline is a project resource (`DisciplinePolicy < ProjectResourcePolicy`), but disciplines are auto-created and permissions are a bit different from the usual pattern.

#### Discipline Resources

- An example of a discipline resource is `Tag`.
- The scaffold generator can build discipline resources by using any of the nesting options other than `none` or `project`.
- Policies inherit from [DisciplineResourcePolicy](../app/policies/discipline_resource_policy.rb).
- DisciplineResourcePolicy provides a Scope query that works for models with a direct belongs_to association to a discipline. Models that are indirectly associated with discipline need to override their Scope queries, as the ActiveRecord association won't work here.
- The scaffold generator provides the correct query in the policy, based on the nesting option.
- Exception: tagable resources (Motor, Cable, etc.) have no policy of their own at all - the tagables controller uses `TagPolicy` for all models.

### Synonyms

Rolify provides various synonyms or short cut names for the role methods. The following synonyms are preferred in the implementation:

- grant is a synonym for add_role and is preferred.
- revoke is a synonym for remove_role and is preferred.
- is_name? is a synonym for has_role?[:name]

### Assigning and Revoking Roles

Only to be used within the roles controller and test setup:

```ruby
# Make a user a project manager (only App Owner can do this)
user.grant(:project_manager, project)

# Make a user a team member
user.grant(:team_member, project)

# Grant admin privileges (only App Owner can do this)
user.grant(:admin) if current_user.app_owner?

# Revoke a user's project manager role
user.revoke(:project_manager, project)

# Revoke a user's team member role
user.revoke(:team_member, project)

# Revoke admin privileges (only App Owner can do this)
user.revoke(:admin) if current_user.app_owner?
```

### Checking Permissions Using Pundit Methods

```ruby
# In controllers
authorize @project

# In views
if policy(@project).edit?
  link_to 'Edit', edit_project_path(@project)
end

if policy(Project).new?
  link_to 'New Project', new_project_path
end

# In policies
def edit?
  user.is_app_owner? || user.is_admin? || user.is_project_manager?(@project)
end
```

### Using Scopes

```ruby
# In controllers
@projects = policy_scope(Project)

# In views
@projects.each do |project|
  if policy(project).edit?
    link_to 'Edit', edit_project_path(project)
  end
end
```

## Best Practices

1. Use the app generators to ensure:
   1. Controllers always check authentication.
   1. Controllers use the Pundit Scope to ensure users only access resources on the current project.
   1. Controllers use the Pundit Scope when setting instance variables from params, to ensure that any param injection is caught.
   1. Controllers will present only disciplines for which the user has permissions when setting up forms.
   1. Policies and policy tests are automatically generated.
1. If a policy needs to be modified, first update the plain language requirements and matrix in this document.
1. All pundit policies have an associated policy test. Use TDD and modify the test first, then modify the policy to pass the test.
1. Run tests after any modification to policies or tests.
1. Keep policy methods focused and testable.
1. Carefully document any custom permission logic in this document.

### Roles Helper

The RolesHelper module provides helper methods for setting up role assignment UI components. It is used by controllers to initialize instance variables needed by the `_role_assignment` partial.

#### Methods

- `setup_role_assignment(resource = nil)` - Main entry point called by controllers. Initializes all instance variables needed for the role assignment form. Handles three cases based on the resource parameter:
  - Resource instance (e.g., `@project`) → Shows roles scoped to that specific instance (`resource.roles`).
  - Resource class (e.g., `Project`) → Shows roles scoped to that resource type but not assigned to any instance (`Role.where(resource_type: "Project", resource_id: nil)`).
  - `nil` → Shows global roles (`Role.where(resource_type: nil)`).
- `role_names` - Builds grouped options for role dropdowns from `Constants.roles`. Returns a hash with translated group labels as keys and arrays of `[translated_name, role_key]` pairs as values. Groups global roles and resource-specific roles separately.
- `role_names_by_resource_type` - Same options as `role_names`, but keyed by the raw resource_type string (e.g. "Project", "" for global) instead of a translated group label. Used by the resource-type-selector Stimulus controller to repopulate the role_name dropdown client-side when the resource type changes, without a server round-trip.
- `prepare_roles_for_display(roles_scope)` - Flattens a scope of roles into an array of hashes suitable for display tables. Each hash contains: role id, user id, resource type, resource label (or "-" if none), role name, user name, and the role object itself. Sorts by resource type, resource label, and role name.
- `group_roles(roles)` - Takes the flattened roles array and groups it hierarchically: first by resource type, then by resource label, then by role name. Returns a nested hash: `{ resource_type => { resource_label => { role_name => [user_names] } } }`.
- `grouped_roles_for_resource(resource)` - Convenience method for the `_role_assignment` partial. Combines `prepare_roles_for_display` and `group_roles` for a specific resource instance.
- Error handling: the module wraps setup logic in a begin/rescue block to catch exceptions and log them to `Rails.logger`, ensuring the UI doesn't crash if role data is malformed.

#### Instance Variables Created by `setup_role_assignment`

| Variable | Content |
|---|---|
| @resource_types | Array for the resource_type dropdown. Format: [[translated_name, class_name], ...]. First element is ['Global', ''], followed by all Rolify resource types (Project, Discipline, etc.) with humanized names |
| @grouped_role_names | Hash for the role_name dropdown. Keys are translated group labels (e.g., "Global Roles"), values are arrays of [translated_role_name, role_key] pairs |
| @role_names_by_resource_type | Same content as @grouped_role_names, grouped differently - keys are raw resource_type strings (e.g. "Project", "" for global) instead of translated labels |
| @users | User.all - all users available for role assignment |
| @roles | ActiveRecord relation of roles to display. Scope varies: specific instance roles, class-wide roles, or all global roles |
| @grouped_roles | Nested hash for display tables. Structure: {resource_type => {resource_label => {role_name => [user_names]}}} |
| @role | New Role instance with resource pre-set (for the create form). Initialized as Role.new(resource: resource) |
| @resource_type | String class name if resource is an instance (e.g., "Project"), else nil |
| @resource_id | ID if resource is a persisted instance, else nil |
| @role_name | nil (placeholder for form binding) |
| @user_id | nil (placeholder for form binding) |

#### Used by the `_role_assignment` Partial

- `@resource_types`, `@grouped_role_names`, `@users` → populate dropdown options.
- `@role_names_by_resource_type` → passed to the resource-type-selector Stimulus controller as JSON, for client-side role_name repopulation.
- `@role` → form model object.
- `@grouped_roles` → display existing roles in tables.
- `@role_return_path` (set by controller, not helper) → redirect after create/destroy.
