class UsersController < ApplicationController
  before_action :set_application
  before_action :set_user, only: %i[edit update destroy]

  def new
    @user = @application.users.build(attribute_list: [])
  end

  def create
    @user = @application.users.build
    save_user
  end

  def edit
  end

  def update
    save_user
  end

  def destroy
    @user.destroy
    redirect_to @application, notice: "User deleted."
  end

  private

  def set_application
    @application = Application.find_by!(slug: params[:application_slug])
  end

  def set_user
    @user = @application.users.find(params[:id])
  end

  def save_user
    @user.assign_attributes(params.expect(user: %i[label name_id name_id_format]).to_h)
    @user.attribute_list = AttributeRows.from_params(params[:attributes])
    if @user.save
      redirect_to @application, notice: "User saved."
    else
      render(@user.new_record? ? :new : :edit, status: :unprocessable_content)
    end
  end
end
